import 'dart:async';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/payments.dart';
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

/// Клиент отметил, когда ещё ему удобно, и мастер сам ставит его туда.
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

  Json order({
    String day = '2027-01-05',
    int hour = 9,
    double? km,
    List<Json> spare = const [],
  }) => {
    'spare': spare,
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
    List<Json> spare = const [],
  }) async =>
      (await by.ok(
            'POST',
            '/bookings',
            order(day: day, hour: hour, km: km, spare: spare),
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
  Json choice(String day, int hour) => {'day': day, 'hour': hour};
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
  DateTime time(Object? text) => DateTime.parse(text! as String);
  Json visit(String day, int hour) => {
    'day': day,
    'hours': [hour],
  };
  List<DateTime> spares(Json booking, {bool onlyFree = false}) => [
    for (final spare in booking['spares'] as List)
      if (!onlyFree || spare['free'] as bool) time(spare['startsAt']),
  ];
  DateTime best(Json booking) => time(
    (booking['spares'] as List).singleWhere(
      (spare) => spare['best'] as bool,
    )['startsAt'],
  );
  Future<Json> edit(TestClient app, int id, List<Json> times) =>
      act(app, id, 'spare', {'times': times});
  const five = '2027-01-05';
  const six = '2027-01-06';

  /// На 5 января, 9–12 взяли Анну, а Бек может ещё 5-го в 15 и 6-го в 9.
  Future<int> moving({double? km}) async {
    final first = await book(anna, km: km == null ? null : 1);
    final second = await book(
      bek,
      km: km,
      spare: [choice(six, 9), choice(five, 15)],
    );
    await act(master, first, 'accept');
    return second;
  }

  group('список', () {
    test('ничего не занимает, его видят обе стороны', () async {
      final id = await book(anna, spare: [choice(six, 9), choice(five, 15)]);
      final free = await slots();
      expect(hoursIn(free, 'days', five), [9, 12, 15, 18]);
      expect(free['spareMax'], 60);
      expect((free['wanted'] as List).single['hour'], 9);
      for (final app in [anna, master]) {
        final seen = await see(app, id);
        expect(spares(seen), [at(5, 15), at(6, 9)]);
        expect(best(seen), at(5, 15));
        expect(seen['wantedAt'], isNull);
      }
      // На чужое запасное можно записаться как обычно.
      await book(vera, hour: 15);
    });

    test('неверные времена не принимаем', () async {
      await act(master, await book(vera, hour: 15), 'accept');
      for (final (spare, error) in [
        ([choice(five, 15)], 'spareTaken'),
        ([choice('2027-01-04', 9)], 'spareTaken'),
        ([choice(five, 9)], 'badRequest'),
        ([choice(six, 9), choice(six, 9)], 'badRequest'),
        ([choice(six, 10)], 'badRequest'),
        (
          [
            for (var day = 6; day < 22; day++)
              for (final hour in [9, 12, 15, 18])
                choice('2027-01-${'$day'.padLeft(2, '0')}', hour),
          ],
          'badRequest',
        ),
      ]) {
        expect(
          await anna.fail('POST', '/bookings', order(spare: spare)),
          error,
          reason: '$spare',
        );
      }
      expect(await db.rows('SELECT * FROM spare_times'), isEmpty);
    });

    test('клиент меняет, пока нет ответа', () async {
      final id = await book(anna, spare: [choice(five, 15)]);
      await act(master, await book(vera, hour: 15), 'accept');
      var seen = await see(anna, id);
      expect(spares(seen), [at(5, 15)]);
      expect(spares(seen, onlyFree: true), isEmpty);
      // Занятое из прежнего списка не ошибка, новое занятое ошибка.
      seen = await edit(anna, id, [choice(five, 15), choice(six, 12)]);
      expect(spares(seen), [at(5, 15), at(6, 12)]);
      expect(await fail(master, id, 'spare', {'times': <Json>[]}), 'notFound');
      await edit(anna, id, []);
      expect(
        await fail(anna, id, 'spare', {
          'times': [choice(five, 15)],
        }),
        'spareTaken',
      );
      await act(master, id, 'accept');
      expect(
        await fail(anna, id, 'spare', {
          'times': [choice(six, 12)],
        }),
        'bookingChanged',
      );
    });

    test(
      'время, на которое клиент просится другой заявкой, не запасное',
      () async {
        final id = await book(anna, spare: [choice(six, 9)]);
        await book(anna, day: six);
        expect(spares(await see(master, id)), isEmpty);
        expect(await fail(master, id, 'accept', visit(six, 9)), 'spareGone');
      },
    );
  });

  group('мастер принимает на запасное', () {
    test('сразу принята, второе согласие не нужно', () async {
      final id = await book(anna, spare: [choice(five, 15), choice(six, 9)]);
      final other = await book(bek, day: six);
      final seen = await act(master, id, 'accept', {
        ...visit(six, 9),
        'hours': [9, 12],
        'arriveAt': '10:30',
      });
      expect(seen['status'], 'accepted');
      expect(
        [
          for (final key in ['startsAt', 'endsAt', 'arriveAt', 'wantedAt'])
            time(seen[key]),
        ],
        [at(6, 9), at(6, 15), at(6, 10, 30), at(5, 9)],
      );
      expect(hoursIn(await slots(), 'busy', six), [9, 12]);
      expect(hoursIn(await slots(), 'busy', five), isNull);
      expect(await status(other), 'moving', reason: 'его время теперь занято');

      // Повтор того же не ошибка, другое время уже да.
      await act(master, id, 'accept', visit(six, 9));
      expect(
        await fail(master, id, 'accept', visit(five, 15)),
        'bookingChanged',
      );
      // Опоздание считаем от нового времени.
      expect(time(seen['onTimeUntil']), at(6, 12, 15));
    });

    test('не отмечал, занято, прошло', () async {
      final id = await book(anna, spare: [choice(five, 15), choice(six, 9)]);
      expect(await fail(master, id, 'accept', visit(five, 18)), 'spareGone');
      await act(master, await book(vera, hour: 15), 'accept');
      expect(await fail(master, id, 'accept', visit(five, 15)), 'slotTaken');
      expect(
        await fail(master, id, 'accept', {
          'day': six,
          'hours': [9, 15],
        }),
        'badRequest',
      );
      await master.ok('PUT', '/me/schedule', {
        'hours': List.filled(7, [9, 12, 15, 18]),
        'daysOff': [six],
      });
      expect(await fail(master, id, 'accept', visit(six, 9)), 'slotClosed');
      expect(spares(await see(master, id), onlyFree: true), isEmpty);
      expect(await status(id), 'pending');
    });

    test('промолчал: само встаёт только на главное', () async {
      final first = await book(anna, spare: [choice(six, 9)]);
      final second = await book(bek, spare: [choice(six, 12)]);
      now = at(4, 11);
      await closeOverdue(db, now);
      final seen = await see(anna, first);
      expect((seen['status'], time(seen['startsAt'])), ('accepted', at(5, 9)));
      expect(await status(second), 'moving');
    });
  });

  group('вместо занятого', () {
    test('одним нажатием на ближайшее свободное', () async {
      final id = await moving();
      final seen = await see(master, id);
      expect(seen['actions'], ['decline', 'propose', 'shift']);
      expect(best(seen), at(5, 15));
      final moved = await act(master, id, 'shift', visit(five, 15));
      expect(moved['status'], 'accepted');
      expect(
        (time(moved['startsAt']), time(moved['wantedAt'])),
        (at(5, 15), at(5, 9)),
      );
      expect(moved['movedFrom'], isNull, reason: 'принятую не переносили');
      await act(master, id, 'shift', visit(five, 15));
      expect(hoursIn(await slots(), 'busy', five), [9, 15]);
      expect(await points(), 0);
    });

    test('свободных нет: прежний порядок', () async {
      final id = await moving();
      await act(master, await book(vera, hour: 15), 'accept');
      await act(master, await book(vera, day: six), 'accept');
      final seen = await see(master, id);
      expect(seen['actions'], ['decline', 'propose']);
      expect(seen['move']['suggested'], isNotEmpty);
      expect(await fail(master, id, 'shift', visit(five, 15)), 'spareGone');

      // Клиент добавил ещё, и мастеру снова хватит одного нажатия.
      await edit(bek, id, [choice(six, 12)]);
      await act(master, id, 'shift', visit(six, 12));
      expect(await status(id), 'accepted');
    });

    test('без дня и без часов нельзя', () async {
      final id = await moving();
      expect(
        await fail(master, id, 'shift', {
          'hours': [15],
        }),
        'badRequest',
      );
      expect(await fail(master, id, 'shift', {'day': five}), 'badRequest');
      expect(await fail(bek, id, 'shift', visit(five, 15)), 'notFound');
    });
  });

  group('перенос принятой', () {
    Future<int> accepted() async {
      final id = await book(
        anna,
        day: six,
        spare: [choice('2027-01-07', 12), choice(six, 12), choice(five, 9)],
      );
      // Работа на два окна: своё же время переносу не мешает.
      await act(master, id, 'accept', {
        'hours': [9, 12],
      });
      return id;
    }

    test('один раз, прежнее время свободно', () async {
      final id = await accepted();
      var seen = await see(master, id);
      expect(seen['actions'], contains('shift'));
      expect(time(seen['shiftUntil']), at(5, 21));
      expect(spares(seen, onlyFree: true), [at(5, 9), at(6, 12), at(7, 12)]);
      seen = await act(master, id, 'shift', visit(six, 12));
      expect(seen['status'], 'accepted');
      expect(
        (time(seen['startsAt']), time(seen['movedFrom'])),
        (at(6, 12), at(6, 9)),
      );
      expect(seen['spares'], isEmpty);
      expect(hoursIn(await slots(), 'busy', six), [12]);
      await act(master, id, 'shift', visit(six, 12));
      expect(
        await fail(master, id, 'shift', visit('2027-01-07', 12)),
        'shiftUsed',
      );
    });

    test('поздно', () async {
      final id = await accepted();
      now = at(5, 21, 1);
      expect(
        await fail(master, id, 'shift', visit('2027-01-07', 12)),
        'shiftLate',
      );
      expect((await see(master, id))['actions'], isNot(contains('shift')));
    });

    test('на слишком скорое время нельзя', () async {
      final id = await accepted();
      now = at(4, 22);
      expect(spares(await see(master, id), onlyFree: true), [
        at(6, 12),
        at(7, 12),
      ]);
      expect(await fail(master, id, 'shift', visit(five, 9)), 'slotClosed');
    });

    test('клиент отказался: ему ничего, мастеру отказ', () async {
      final id = await accepted();
      await act(master, id, 'shift', visit(six, 12));
      expect(await points(), 0);
      // За час до визита обычная отмена была бы поздней.
      now = at(6, 11);
      await act(anna, id, 'cancel');
      expect(await db.rows('SELECT * FROM client_events'), isEmpty);
      expect(await points(), 1);
      final items =
          (await master.ok('GET', '/me/reliability'))['items'] as List;
      expect(items.single['kind'], 'declined');
    });

    test('окно уже началось: отмена обычная, не отказ мастера', () async {
      final id = await accepted();
      await act(master, id, 'shift', visit(six, 12));
      now = at(6, 13);
      await act(anna, id, 'cancel');
      expect(await db.rows('SELECT * FROM client_events'), hasLength(1));
      expect(await points(), 0);
    });

    test('не пришёл в новое время: неявка', () async {
      final id = await accepted();
      await act(master, id, 'shift', visit(six, 12));
      now = at(6, 12, 30);
      expect(await fail(anna, id, 'no-show'), 'noShowEarly');
      now = at(6, 15, 30);
      expect((await act(anna, id, 'no-show'))['status'], 'no_show');
    });

    test('у работы есть и другие часы: не переносим', () async {
      final id = await accepted();
      await db.rows(
        'INSERT INTO busy_times (booking_id, master_id, kind, starts_at, '
        "ends_at) VALUES (@id, @master, 'work', @start::timestamptz, "
        '@end::timestamptz)',
        {'id': id, 'master': masterId, 'start': at(8, 9), 'end': at(8, 12)},
      );
      expect(await fail(master, id, 'shift', visit(six, 12)), 'bookingChanged');
    });
  });

  group('гонки', () {
    /// Оба ответа пришли, ни одного сбоя сервера.
    void noCrash(List<(int, Json)> results) => expect([
      for (final (code, json) in results)
        if (code >= 500) json,
    ], isEmpty);

    test('двое с общим запасным: достаётся одному', () async {
      for (var round = 0; round < 5; round++) {
        await db.execute('TRUNCATE bookings CASCADE');
        final first = await book(vera);
        final ids = [
          await book(anna, spare: [choice(six, 9)]),
          await book(bek, spare: [choice(six, 9)]),
        ];
        await act(master, first, 'accept');
        final results = await Future.wait([
          for (final id in ids)
            master.send('POST', '/bookings/$id/shift', visit(six, 9)),
        ]);
        noCrash(results);
        expect(results.where((result) => result.$1 == 200), hasLength(1));
        expect(
          results.singleWhere((result) => result.$1 != 200).$2['error'],
          'spareGone',
          reason: 'других свободных у него нет',
        );
        expect(
          {for (final id in ids) await status(id)},
          {'accepted', 'moving'},
        );
      }
    });

    test('время заняли во время нажатия', () async {
      for (var round = 0; round < 5; round++) {
        await db.execute('TRUNCATE bookings CASCADE');
        final id = await book(anna, spare: [choice(six, 9)]);
        final other = await book(bek, day: six);
        final results = await Future.wait([
          master.send('POST', '/bookings/$id/accept', visit(six, 9)),
          master.send('POST', '/bookings/$other/accept'),
        ]);
        noCrash(results);
        expect(results.where((result) => result.$1 == 200), hasLength(1));
        // Не вышло с запасным: главное время Анны на месте.
        expect(
          await status(id),
          results.first.$1 == 200 ? 'accepted' : 'pending',
        );
        expect(await db.rows('SELECT * FROM busy_times'), hasLength(1));
      }
    });

    test('клиент убрал время, пока мастер принимал', () async {
      for (var round = 0; round < 5; round++) {
        await db.execute('TRUNCATE bookings CASCADE');
        final id = await book(anna, spare: [choice(six, 9)]);
        final [accepting, editing] = await Future.wait([
          master.send('POST', '/bookings/$id/accept', visit(six, 9)),
          anna.send('POST', '/bookings/$id/spare', {'times': <Json>[]}),
        ]);
        noCrash([accepting, editing]);
        if (accepting.$1 == 200) {
          expect(editing.$2['error'], 'bookingChanged');
          expect(await status(id), 'accepted');
        } else {
          expect(accepting.$2['error'], 'spareGone');
          expect(editing.$1, 200);
          expect(await status(id), 'pending');
        }
      }
    });

    test('нажал дважды: перенос один', () async {
      final id = await moving();
      final results = await Future.wait([
        for (var i = 0; i < 3; i++)
          master.send('POST', '/bookings/$id/shift', visit(five, 15)),
      ]);
      expect({for (final result in results) result.$1}, {200});
      final log = await db.rows(
        "SELECT 1 AS yes FROM booking_events WHERE kind = 'move_shifted'",
      );
      expect(log, hasLength(1));
    });

    test('перенос принятой и отмена сразу', () async {
      for (var round = 0; round < 5; round++) {
        await db.execute('TRUNCATE bookings CASCADE');
        final id = await book(anna, day: six, spare: [choice(six, 15)]);
        await act(master, id, 'accept');
        final results = await Future.wait([
          master.send('POST', '/bookings/$id/shift', visit(six, 15)),
          anna.send('POST', '/bookings/$id/cancel'),
        ]);
        noCrash(results);
        expect(results.last.$1, 200);
        expect(await status(id), 'cancelled');
        expect(await db.rows('SELECT * FROM busy_times'), isEmpty);
      }
    });
  });

  group('проезд', () {
    setUp(zone);
    Json pay(int price) => {'price': price, 'agreeToPay': true};

    test('мастер называет цену сразу за запасное время', () async {
      final id = await book(anna, km: 19.9, spare: [choice(six, 9)]);
      final seen = await act(master, id, 'offer', {
        'price': 50000,
        ...visit(six, 9),
      });
      expect((seen['status'], seen['turn']), ('pending', 'client'));
      expect(time(seen['startsAt']), at(6, 9));
      expect(bank.balance, 0);
      expect(hoursIn(await slots(), 'busy', six), isNull);
      await act(anna, id, 'accept', {'price': 50000});
      expect(await status(id), 'accepted');
      expect(bank.balance, 50000);
    });

    test(
      'клиент цену назвал: мастер принимает на запасное, списали один раз',
      () async {
        final id = await book(anna, km: 19.9, spare: [choice(six, 9)]);
        await act(master, id, 'offer', {'price': 60000});
        await act(anna, id, 'offer', pay(50000));
        final body = {...visit(six, 9), 'price': 50000};
        final results = await Future.wait([
          for (var i = 0; i < 2; i++)
            master.send('POST', '/bookings/$id/accept', body),
        ]);
        expect({for (final result in results) result.$1}, {200});
        expect(await status(id), 'accepted');
        expect(bank.balance, 50000);
        expect(bank.charged, hasLength(1));
      },
    );

    test('вместо занятого: цену клиента принимает вместе с временем', () async {
      final id = await book(bek, km: 19.9, spare: [choice(six, 9)]);
      await act(master, id, 'offer', {'price': 60000});
      await act(bek, id, 'offer', pay(50000));
      await act(master, await book(anna, km: 1), 'accept');
      expect(await status(id), 'moving');
      expect(
        await fail(master, id, 'shift', {...visit(six, 9), 'price': 60000}),
        'priceChanged',
      );
      await act(master, id, 'shift', {...visit(six, 9), 'price': 50000});
      expect(await status(id), 'accepted');
      expect(bank.balance, 50000);
    });

    test('о цене ещё не говорили: сначала время, потом цена', () async {
      final id = await moving(km: 19.9);
      final seen = await act(master, id, 'shift', visit(six, 9));
      expect((seen['status'], seen['turn']), ('pending', 'master'));
      await act(master, id, 'offer', {'price': 50000});
      await act(bek, id, 'accept', {'price': 50000});
      expect(await status(id), 'accepted');
      expect(bank.balance, 50000);
    });

    test('оплата не прошла: время свободно, клиент платит снова', () async {
      final id = await book(bek, km: 19.9, spare: [choice(six, 9)]);
      await act(master, id, 'offer', {'price': 60000});
      await act(bek, id, 'offer', pay(50000));
      bank.answer = ChargeResult.failed;
      await act(master, id, 'accept', {...visit(six, 9), 'price': 50000});
      expect(await status(id), 'pending');
      expect(hoursIn(await slots(), 'busy', six), isNull);
      // О цене договорились: список времён больше не меняем.
      expect(
        await fail(bek, id, 'spare', {'times': <Json>[]}),
        'bookingChanged',
      );
      bank.answer = ChargeResult.paid;
      await act(bek, id, 'pay');
      final seen = await see(bek, id);
      expect((seen['status'], time(seen['startsAt'])), ('accepted', at(6, 9)));
    });

    test('принятую перенёс: деньги с записью, при отказе вернулись', () async {
      final id = await book(anna, km: 19.9, spare: [choice(six, 9)]);
      await act(master, id, 'offer', {'price': 50000});
      await act(anna, id, 'accept', {'price': 50000});
      now = at(4, 12);
      final seen = await act(master, id, 'shift', visit(six, 9));
      expect(seen['status'], 'accepted');
      expect(bank.balance, 50000);
      final mine = await see(anna, id);
      expect(time(mine['travel']['payment']['refundUntil']), at(6, 9));
      now = at(6, 8);
      await act(anna, id, 'cancel');
      await payments.settle(db);
      expect(bank.balance, 0);
      expect(await points(), 1);
    });
  });
}
