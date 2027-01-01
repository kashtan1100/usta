import 'dart:async';
import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/payments.dart';
import 'package:usta_server/reliability.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Время в Ташкенте. 4 января 2027 года это понедельник.
DateTime at(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute);

/// Банк, который думает, пока его не отпустят.
class SlowBank extends Bank {
  Completer<void>? gate;
  final asked = <int>[];

  @override
  Future<ChargeResult> charge(Charge charge) async {
    asked.add(charge.bookingId);
    await gate?.future;
    return super.charge(charge);
  }
}

typedef Json = Map<String, dynamic>;

/// Одно время хотят несколько клиентов.
void main() {
  late Pool<void> db;
  late DateTime now;
  late SlowBank bank;
  late Payments payments;
  late Handler handler;
  late TestClient anna, bek, vera, master;
  late int masterId;

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = at(4, 10);
    bank = SlowBank();
    payments = Payments(bank, clock: () => now);
    handler = createHandler(
      db,
      Config.load(overrides: {'DEV': 'true'}),
      payments: payments,
      clock: () => now,
    );
    Future<TestClient> person(String phone) async {
      final app = TestClient(handler);
      await app.signIn(phone);
      return app;
    }

    [anna, bek, vera] = [
      await person('901234561'),
      await person('901234562'),
      await person('901234564'),
    ];
    master = TestClient(handler);
    masterId = (await master.signIn('901234563', role: 'master'))['id'] as int;
    await master.ok('PUT', '/me/master', {
      'fullName': 'Шерзод Каримов',
      'trades': ['plumber'],
      'experience': 'over9',
      'districts': 'Чиланзар',
      'priceFrom': 150000,
    });
  });

  Json order({String day = '2027-01-05', int hour = 9, double? km}) => {
    'masterId': masterId,
    'task': 'Течёт кран',
    'address': 'Чиланзар, дом 12',
    'day': day,
    'hour': hour,
    if (km != null) ...{'lat': 41.28 + km / 111.31949, 'lng': 69.2},
  };
  Future<int> book(
    TestClient by, {
    String day = '2027-01-05',
    int hour = 9,
    double? km,
  }) async =>
      (await by.ok(
            'POST',
            '/bookings',
            order(day: day, hour: hour, km: km),
          ))['id']
          as int;
  Future<Json> see(TestClient app, int id) => app.ok('GET', '/bookings/$id');
  Future<String> status(int id) async =>
      (await db.row('SELECT status FROM bookings WHERE id = @id', {
            'id': id,
          }))!['status']
          as String;
  Future<Json> act(TestClient app, int id, String action, [Object? body]) =>
      app.ok('POST', '/bookings/$id/$action', body);
  Future<String> fail(TestClient app, int id, String action, [Object? body]) =>
      app.fail('POST', '/bookings/$id/$action', body);
  Json option(String day, List<int> hours, [String? arriveAt]) => {
    'day': day,
    'hours': hours,
    'arriveAt': ?arriveAt,
  };
  Json options(List<Json> list) => {'options': list};
  Json choice(String day, int hour) => {'day': day, 'hour': hour};
  int optionId(Json booking, [int index = 0]) =>
      booking['move']['options'][index]['id'] as int;
  Future<void> zone() => master.ok('PUT', '/me/zones', {
    'zones': [
      {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
    ],
    'nearKm': 3,
  });
  Future<Json> slots() => anna.ok('GET', '/masters/$masterId/slots');
  List<dynamic>? hoursIn(Json slots, String key, String day) {
    for (final item in slots[key] as List) {
      if (item['day'] == day) return item['hours'] as List;
    }
    return null;
  }

  Future<double> points() async =>
      ((await master.ok('GET', '/me/reliability'))['points'] as num).toDouble();

  /// Мастер принял Анну на 5 января, 9–12. Беку нужно другое время.
  Future<(int, int)> moving() async {
    final first = await book(anna);
    final second = await book(bek);
    await act(master, first, 'accept');
    return (first, second);
  }

  group('занятое время', () {
    test('заявки окно не занимают, принятая занимает', () async {
      final first = await book(anna);
      await book(bek);
      var free = await slots();
      expect(hoursIn(free, 'days', '2027-01-05'), [9, 12, 15, 18]);
      expect(free['busy'], isEmpty);
      expect(free['wanted'], [
        {'day': '2027-01-05', 'hour': 9, 'count': 2},
      ]);
      expect(await anna.fail('POST', '/bookings', order()), 'alreadyBooked');
      expect((await see(master, first))['rivals'], 1);
      expect((await see(anna, first))['rivals'], 0, reason: 'только мастеру');

      await act(master, first, 'accept');
      free = await slots();
      expect(hoursIn(free, 'days', '2027-01-05'), [12, 15, 18]);
      expect(free['busy'], [
        {
          'day': '2027-01-05',
          'hours': [9],
        },
      ]);
      expect(free['wanted'], isEmpty);
      expect(await vera.fail('POST', '/bookings', order()), 'slotTaken');
    });

    test('день забит: занято отдельно от выходного и прошедшего', () async {
      now = at(4, 11, 45);
      for (final hour in [15, 18]) {
        await act(
          master,
          await book(anna, day: '2027-01-04', hour: hour),
          'accept',
        );
      }
      final free = await slots();
      expect(hoursIn(free, 'days', '2027-01-04'), isNull);
      // 9 и 12 уже поздно, красными их не показываем.
      expect(hoursIn(free, 'busy', '2027-01-04'), [15, 18]);
      final own = await master.ok('GET', '/me/schedule');
      expect(own['fullDays'], ['2027-01-04']);
      expect(own['bookedDays'], ['2027-01-04']);

      await master.ok('PUT', '/me/schedule', {
        'hours': List.filled(7, [9, 12, 15, 18]),
        'daysOff': ['2027-01-06'],
      });
      final after = await slots();
      expect(hoursIn(after, 'days', '2027-01-06'), isNull);
      expect(hoursIn(after, 'busy', '2027-01-06'), isNull);
    });

    test('мастер принял двоих сразу: прошёл один', () async {
      final ids = [await book(anna), await book(bek), await book(vera)];
      final results = await Future.wait([
        for (final id in ids) master.send('POST', '/bookings/$id/accept'),
      ]);
      expect(results.where((result) => result.$1 == 200), hasLength(1));
      expect(
        {
          for (final (code, json) in results)
            if (code != 200) json['error'],
        },
        {'bookingChanged'},
      );
      final all = [for (final id in ids) await status(id)]..sort();
      expect(all, ['accepted', 'moving', 'moving']);
    });

    test('клиент и мастер жмут всё сразу: ничего не зависает', () async {
      final ids = [
        for (final app in [anna, bek, vera])
          for (final hour in [9, 12]) await book(app, hour: hour),
      ];
      final results = await Future.wait([
        for (final id in ids) ...[
          master.send('POST', '/bookings/$id/accept'),
          closeOverdue(db, now).then((_) => (200, const <String, dynamic>{})),
        ],
        anna.send('POST', '/bookings/${ids[0]}/cancel'),
        bek.send('POST', '/bookings', order(hour: 15)),
        vera.send('POST', '/bookings', order(hour: 15)),
      ]);
      expect(results.where((result) => result.$1 >= 500), isEmpty);
      final busy = await db.rows('SELECT starts_at FROM busy_times');
      expect(busy.length, lessThanOrEqualTo(2));
    });
  });

  group('мастер подтверждает часы', () {
    test('несколько окон подряд и час приезда', () async {
      final id = await book(anna);
      final next = await book(bek, hour: 12);
      for (final (body, error) in [
        ({'hours': <int>[]}, 'badRequest'),
        (
          {
            'hours': [12],
          },
          'badRequest',
        ),
        (
          {
            'hours': [9, 15],
          },
          'badRequest',
        ),
        (
          {
            'hours': [9],
            'arriveAt': '12:00',
          },
          'badRequest',
        ),
        (
          {
            'hours': [9],
            'arriveAt': '10:10',
          },
          'badRequest',
        ),
      ]) {
        expect(await fail(master, id, 'accept', body), error);
      }
      final booking = await act(master, id, 'accept', {
        'hours': [9, 12],
        'arriveAt': '10:30',
      });
      expect(booking['status'], 'accepted');
      expect(DateTime.parse(booking['endsAt'] as String), at(5, 15));
      expect(DateTime.parse(booking['windowEndsAt'] as String), at(5, 12));
      expect(DateTime.parse(booking['arriveAt'] as String), at(5, 10, 30));
      expect(await status(next), 'moving', reason: 'соседнее окно тоже занято');

      // Опоздание и неявка считаются от первого окна.
      expect(DateTime.parse(booking['onTimeUntil'] as String), at(5, 12, 15));
      expect(DateTime.parse(booking['noShowFrom'] as String), at(5, 12, 30));
      now = at(5, 12, 30);
      expect((await act(anna, id, 'no-show'))['status'], 'no_show');
    });

    test('соседнее окно занято или нерабочее', () async {
      await act(master, await book(bek, hour: 12), 'accept');
      final id = await book(anna);
      expect(
        await fail(master, id, 'accept', {
          'hours': [9, 12],
        }),
        'slotTaken',
      );
      await master.ok('PUT', '/me/schedule', {
        'hours': List.filled(7, [9, 12, 15]),
        'daysOff': <String>[],
      });
      final late = await book(anna, hour: 15);
      expect(
        await fail(master, late, 'accept', {
          'hours': [15, 18],
        }),
        'slotClosed',
      );
      expect(await status(late), 'pending');
    });
  });

  group('другое время', () {
    test('предложил, клиент согласился: сразу принята', () async {
      final (_, second) = await moving();
      var mine = await see(bek, second);
      expect((mine['status'], mine['turn']), ('moving', 'master'));
      expect(mine['actions'], ['cancel', 'choose', 'spare']);
      expect(mine['move']['reason'], 'taken');
      expect(mine['move']['suggested'], isEmpty, reason: 'подсказка мастеру');

      var his = await see(master, second);
      expect(his['address'], '');
      expect(his['actions'], ['decline', 'propose']);
      expect(his['declineCost'], 0);
      expect(
        [
          for (final item in his['move']['suggested'] as List)
            DateTime.parse(item['startsAt'] as String),
        ],
        [at(5, 12), at(5, 15), at(5, 18)],
      );

      final body = options([
        option('2027-01-05', [12], '13:00'),
        option('2027-01-06', [9, 12]),
      ]);
      his = await act(master, second, 'propose', body);
      expect((his['turn'], his['move']['roundsLeft']), ('client', 2));
      await act(master, second, 'propose', body);
      expect(
        await fail(
          master,
          second,
          'propose',
          options([
            option('2027-01-07', [9]),
          ]),
        ),
        'notYourTurn',
      );

      mine = await see(bek, second);
      expect(mine['actions'], ['cancel', 'take', 'choose', 'spare']);
      expect(mine['move']['options'], hasLength(2));
      final take = {'optionId': optionId(mine)};
      mine = await act(bek, second, 'take', take);
      expect(mine['status'], 'accepted');
      expect(mine['move'], isNull);
      expect(DateTime.parse(mine['startsAt'] as String), at(5, 12));
      expect(DateTime.parse(mine['arriveAt'] as String), at(5, 13));
      expect(mine['arrivalCode'], isNotNull);
      // Повтор после обрыва связи.
      expect((await act(bek, second, 'take', take))['status'], 'accepted');
      expect(await points(), 0);
    });

    test('неверные варианты', () async {
      final (_, second) = await moving();
      for (final (list, error) in [
        (<Json>[], 'badRequest'),
        (
          [
            option('2027-01-06', [9]),
            option('2027-01-06', [9, 12]),
          ],
          'badRequest',
        ),
        (
          [
            for (final hour in [9, 12, 15, 18]) option('2027-01-06', [hour]),
          ],
          'badRequest',
        ),
        (
          [
            option('2027-01-05', [9]),
          ],
          'slotTaken',
        ),
        (
          [
            option('2027-01-04', [9]),
          ],
          'slotClosed',
        ),
        (
          [
            option('2027-06-04', [9]),
          ],
          'slotClosed',
        ),
      ]) {
        expect(await fail(master, second, 'propose', options(list)), error);
      }
      expect(await fail(bek, second, 'propose', options([])), 'notFound');
      expect(
        await fail(vera, second, 'choose', choice('2027-01-06', 9)),
        'notFound',
      );
      final pending = await book(vera, hour: 15);
      expect(
        await fail(
          master,
          pending,
          'propose',
          options([
            option('2027-01-06', [9]),
          ]),
        ),
        'bookingChanged',
        reason: 'время свободно: только принять или отказать',
      );
    });

    test('двое взяли последний вариант сразу: прошёл один', () async {
      final first = await book(anna);
      final second = await book(bek);
      final third = await book(vera);
      await act(master, first, 'accept');
      final same = options([
        option('2027-01-06', [9]),
      ]);
      final b = await act(master, second, 'propose', same);
      final v = await act(master, third, 'propose', same);
      final results = await Future.wait([
        bek.send('POST', '/bookings/$second/take', {'optionId': optionId(b)}),
        vera.send('POST', '/bookings/$third/take', {'optionId': optionId(v)}),
      ]);
      expect(results.where((result) => result.$1 == 200), hasLength(1));
      // Второму честно: время заняли, вариантов больше нет.
      final (_, refused) = results.firstWhere((result) => result.$1 != 200);
      expect((refused['error'], refused['left']), ('optionTaken', 0));
      // Ждём, что мастер предложит ещё.
      final (loser, app) = results.first.$1 == 200
          ? (third, vera)
          : (second, bek);
      final seen = await see(app, loser);
      expect((seen['status'], seen['turn']), ('moving', 'master'));
      expect(seen['move']['options'], isEmpty);
    });

    test('вариант заняли, остальные видны', () async {
      final (_, second) = await moving();
      await act(
        master,
        second,
        'propose',
        options([
          option('2027-01-05', [12]),
          option('2027-01-06', [9]),
        ]),
      );
      final other = await book(vera, hour: 12);
      await act(master, other, 'accept');
      final seen = await see(bek, second);
      expect(
        [for (final item in seen['move']['options'] as List) item['free']],
        [false, true],
      );
      final (code, json) = await bek.send('POST', '/bookings/$second/take', {
        'optionId': optionId(seen),
      });
      expect((code, json['error'], json['left']), (409, 'optionTaken', 1));
      await act(bek, second, 'take', {'optionId': optionId(seen, 1)});
      expect(await status(second), 'accepted');
    });

    test('клиент выбрал своё: мастеру снова на ответ', () async {
      final (_, second) = await moving();
      expect(
        await fail(bek, second, 'choose', choice('2027-01-05', 9)),
        'slotTaken',
      );
      final seen = await act(bek, second, 'choose', choice('2027-01-06', 15));
      expect((seen['status'], seen['turn']), ('pending', 'master'));
      expect(seen['move'], isNull);
      await act(bek, second, 'choose', choice('2027-01-06', 15));
      // Время свободно, поэтому отказ уже обычный.
      expect((await see(master, second))['declineCost'], 1);
      await act(master, second, 'decline');
      expect(await points(), 1);
    });

    test('не больше трёх раундов', () async {
      final (_, second) = await moving();
      for (var round = 1; round <= 3; round++) {
        final day = '2027-01-${'${5 + round}'.padLeft(2, '0')}';
        final seen = await act(
          master,
          second,
          'propose',
          options([
            option(day, [9]),
          ]),
        );
        expect(seen['move']['round'], round);
        await act(master, await book(vera, day: day), 'accept');
      }
      final seen = await see(bek, second);
      expect((seen['turn'], seen['move']['roundsLeft']), ('client', 0));
      expect(seen['actions'], ['cancel', 'choose', 'spare']);
      expect(
        await fail(bek, second, 'take', {'optionId': optionId(seen)}),
        'optionTaken',
      );
      expect((await see(master, second))['actions'], ['decline']);
    });

    test('разным клиентам разные подсказки', () async {
      final first = await book(anna);
      final ids = [await book(bek), await book(vera)];
      await act(master, first, 'accept');
      final starts = [
        for (final id in ids)
          for (final item
              in (await see(master, id))['move']['suggested'] as List)
            item['startsAt'],
      ];
      expect(starts, hasLength(6));
      expect(starts.toSet(), hasLength(6));
    });
  });

  group('сроки', () {
    test('промолчал: закрепилась самая ранняя, остальным перенос', () async {
      final first = await book(anna);
      now = at(4, 10, 20);
      final second = await book(bek);
      // Сервер был выключен, вышли сразу оба срока.
      now = at(4, 15);
      await Future.wait([for (var i = 0; i < 4; i++) closeOverdue(db, now)]);
      final seen = await see(anna, first);
      expect((seen['status'], seen['autoAccepted']), ('accepted', true));
      expect(await status(second), 'moving');
      final events = await db.rows(
        "SELECT booking_id FROM rating_events WHERE kind = 'no_answer'",
      );
      expect([for (final row in events) row['booking_id']], [first]);
    });

    test('подсказка о молчании знает, чья заявка раньше', () async {
      final first = await book(anna);
      final second = await book(bek);
      expect((await see(master, first))['silence']['result'], 'accepted');
      expect((await see(master, second))['silence']['result'], 'moving');
      await act(master, first, 'accept');
      final silence = (await see(master, second))['silence'];
      expect((silence['result'], silence['cost']), ('clientChooses', 1));
    });

    test('не предложил вовремя: выбирает клиент, мастеру балл', () async {
      final (_, second) = await moving();
      now = at(4, 11);
      await closeOverdue(db, now);
      var seen = await see(bek, second);
      expect((seen['turn'], seen['move']['silent']), ('client', true));
      expect(seen['actions'], ['cancel', 'choose', 'spare']);
      expect(await points(), 1);
      final items =
          (await master.ok('GET', '/me/reliability'))['items'] as List;
      expect(items.single['kind'], 'silent');
      expect(
        await fail(
          master,
          second,
          'propose',
          options([
            option('2027-01-06', [9]),
          ]),
        ),
        'notYourTurn',
      );

      // Клиент тоже не ответил: закрываем без последствий для него.
      now = at(5, 11);
      await closeOverdue(db, now);
      seen = await see(bek, second);
      expect((seen['status'], seen['move']['reason']), ('expired', 'taken'));
      expect(await db.rows('SELECT * FROM client_events'), isEmpty);
      expect(await points(), 1, reason: 'второй раз не считаем');
    });

    test('промолчал, но потом принял: балла нет', () async {
      final (_, second) = await moving();
      now = at(4, 11);
      await act(bek, second, 'choose', choice('2027-01-06', 9));
      expect(await points(), 1);
      await act(master, second, 'accept');
      expect(await points(), 0);
    });

    test('отказ занятому в счёт не идёт', () async {
      final (_, second) = await moving();
      final before = await master.ok('GET', '/me/reliability');
      await act(master, second, 'decline');
      final after = await master.ok('GET', '/me/reliability');
      expect((after['points'], after['total']), (0, before['total']));
      expect(after['items'], isEmpty);
    });
  });

  group('расписание', () {
    test('выходной: заявки в перенос, принятые на месте', () async {
      final kept = await book(anna, day: '2027-01-06');
      await act(master, kept, 'accept');
      final waiting = await book(bek, day: '2027-01-07');
      final evening = await book(vera, hour: 18);
      final before = await master.ok('GET', '/me/schedule');
      expect(before['waiting'], [
        {'day': '2027-01-05', 'hour': 18, 'count': 1},
        {'day': '2027-01-07', 'hour': 9, 'count': 1},
      ]);
      Future<Json> save(List<String> off) => master.ok('PUT', '/me/schedule', {
        'hours': List.filled(7, [9, 12, 15]),
        'daysOff': off,
      });
      final saved = await save(['2027-01-07']);
      expect(saved['moved'], 2);
      expect(saved['waiting'], isEmpty);
      expect(await status(kept), 'accepted');
      expect(await status(evening), 'moving');
      final seen = await see(master, waiting);
      expect(seen['move']['reason'], 'schedule');
      // Закрыл время сам: отказ считается.
      expect(seen['declineCost'], 1);
      await act(master, waiting, 'decline');
      expect(await points(), 1);
      expect((await save(['2027-01-07']))['moved'], 0);
    });
  });

  test('в пределе заявок и те, кому подбирают время', () async {
    final (_, second) = await moving();
    for (var day = 6; day < 10; day++) {
      await book(bek, day: '2027-01-0$day');
    }
    expect(
      await bek.fail('POST', '/bookings', order(day: '2027-01-12')),
      'tooManyBookings',
    );
    // Своё время выбрать можно и на пределе.
    await act(bek, second, 'choose', choice('2027-01-12', 9));
  });

  test('на паузе мастера перенос продолжается', () async {
    final (_, second) = await moving();
    await db.rows(
      'INSERT INTO master_pauses (master_id, starts_at, ends_at, points, total) '
      "VALUES (@id, @now::timestamptz, @now::timestamptz + interval '3 days', "
      '500, 5)',
      {'id': masterId, 'now': now},
    );
    expect((await slots())['days'], isEmpty);
    expect((await slots())['busy'], isEmpty);
    final own = await bek.ok('GET', '/bookings/$second/slots');
    expect(hoursIn(own, 'days', '2027-01-05'), [12, 15, 18]);
    expect(await vera.fail('GET', '/bookings/$second/slots'), 'notFound');
    await act(bek, second, 'choose', choice('2027-01-06', 9));
  });

  group('проезд и деньги', () {
    /// Договорились о 50 000, но клиент ещё не согласился.
    Future<int> offered(TestClient by) async {
      await zone();
      final id = await book(by, km: 19.9);
      await act(master, id, 'offer', {'price': 50000});
      return id;
    }

    Json pay(int price) => {'price': price, 'agreeToPay': true};

    test('пока деньги в пути, время держим, потом остальные ждут', () async {
      final far = await offered(anna);
      final near = await book(bek, km: 1);
      final waiting = await book(vera, km: 2);
      bank.gate = Completer();
      final paying = act(anna, far, 'accept', {'price': 50000});
      while (bank.asked.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(hoursIn(await slots(), 'busy', '2027-01-05'), [9]);
      expect(await fail(master, near, 'accept'), 'slotHeld');
      // Срок вышел, но чем кончится оплата, неизвестно.
      now = at(4, 12);
      await closeOverdue(db, now);
      expect(await status(near), 'pending');
      now = at(4, 10, 30);
      bank.gate!.complete();
      expect((await paying)['status'], 'accepted');
      expect([await status(near), await status(waiting)], ['moving', 'moving']);
      expect(bank.balance, 50000);
    });

    test('не прошло: время свободно, за чужое не списываем', () async {
      final far = await offered(anna);
      final near = await book(bek, km: 1);
      bank.answer = ChargeResult.failed;
      await act(anna, far, 'accept', {'price': 50000});
      expect(hoursIn(await slots(), 'busy', '2027-01-05'), isNull);
      bank.answer = ChargeResult.paid;
      // Бека принимают и Анна платит в одну секунду.
      final results = await Future.wait([
        master.send('POST', '/bookings/$near/accept'),
        anna.send('POST', '/bookings/$far/pay'),
      ]);
      expect(results.where((result) => result.$1 == 200), hasLength(1));
      final isPaid = results.last.$1 == 200;
      expect(bank.balance, isPaid ? 50000 : 0);
      expect(await status(far), isPaid ? 'accepted' : 'moving');
      expect(await status(near), isPaid ? 'moving' : 'accepted');
    });

    Future<int> agreedAndMoved() async {
      final far = await offered(anna);
      bank.answer = ChargeResult.failed;
      await act(anna, far, 'accept', {'price': 50000});
      bank.answer = ChargeResult.paid;
      await act(master, await book(bek, km: 1), 'accept');
      expect(await status(far), 'moving');
      return far;
    }

    test('согласованная цена переходит на вариант мастера', () async {
      final far = await agreedAndMoved();
      final seen = await act(
        master,
        far,
        'propose',
        options([
          option('2027-01-06', [9]),
        ]),
      );
      expect(seen['travel']['price'], 50000);
      final take = {'optionId': optionId(seen)};
      expect(await fail(anna, far, 'take', take), 'priceChanged');
      expect(
        await fail(anna, far, 'take', {...take, 'price': 50000}),
        'agreeToPay',
      );
      expect(bank.balance, 0);
      final mine = await act(anna, far, 'take', {...take, ...pay(50000)});
      expect(mine['status'], 'accepted');
      expect(DateTime.parse(mine['startsAt'] as String), at(6, 9));
      expect(bank.balance, 50000);
    });

    test('и на своё время: мастер принимает ту же цену', () async {
      final far = await agreedAndMoved();
      final mine = await act(anna, far, 'choose', {
        ...choice('2027-01-06', 9),
        ...pay(50000),
      });
      expect((mine['status'], mine['turn']), ('pending', 'master'));
      expect(mine['travel']['chargeOnAccept'], isTrue);
      expect(mine['travel']['payment'], isNull);
      expect(bank.balance, 0);
      final his = await act(master, far, 'accept', {'price': 50000});
      expect(his['status'], 'accepted');
      expect(bank.balance, 50000);
    });

    test('цену ещё обсуждали: торг продолжается с того же места', () async {
      final far = await offered(anna);
      await act(master, await book(bek, km: 1), 'accept');
      final seen = await act(
        master,
        far,
        'propose',
        options([
          option('2027-01-06', [9]),
        ]),
      );
      final mine = await act(anna, far, 'take', {'optionId': optionId(seen)});
      expect((mine['status'], mine['turn']), ('pending', 'client'));
      expect(mine['travel']['offers'], hasLength(1));
      await act(anna, far, 'accept', {'price': 50000});
      expect(await status(far), 'accepted');
    });

    test('деньги пришли после начала окна: вернули', () async {
      final far = await offered(anna);
      bank.gate = Completer();
      final paying = act(anna, far, 'accept', {'price': 50000});
      while (bank.asked.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      now = at(5, 9);
      await closeOverdue(db, now);
      expect(await status(far), 'expired');
      expect(await db.rows('SELECT * FROM busy_times'), isEmpty);
      bank.gate!.complete();
      await paying;
      await payments.settle(db);
      expect(bank.balance, 0);
    });

    test('длинная работа за доплату держит все окна', () async {
      await zone();
      final far = await book(anna, km: 19.9);
      await act(master, far, 'offer', {
        'price': 50000,
        'hours': [9, 12],
        'arriveAt': '11:00',
      });
      // Соседнее окно мастер потом отдал другому.
      await act(master, await book(bek, hour: 12, km: 1), 'accept');
      final seen = await see(anna, far);
      expect(seen['status'], 'pending');
      expect(DateTime.parse(seen['endsAt'] as String), at(5, 12));
      await act(anna, far, 'accept', {'price': 50000});
      expect(await status(far), 'accepted');
    });
  });

  test('список и календарь показывают перенос', () async {
    final (_, second) = await moving();
    final response = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost:8090/bookings'),
        headers: {'authorization': 'Bearer ${bek.token}'},
      ),
    );
    final list = jsonDecode(await response.readAsString()) as List;
    expect((list.single['id'], list.single['status']), (second, 'moving'));
    await startPauses(db, now);
  });
}
