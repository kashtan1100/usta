import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/estimates.dart';
import 'package:usta_server/payments.dart';
import 'package:usta_server/schedule.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Время в Ташкенте. 5 января 2027 года это вторник.
DateTime at(int day, int hour, [int minute = 0, int second = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute, second);

/// Смета, дополнения, время под работу, приёмка и возврат части денег.
/// Запись в тестах на 5 января, 9–12, мастер на месте в 10.
void main() {
  late Pool<void> db;
  late DateTime now;
  late Bank bank;
  late Payments payments;
  late TestClient client, other, master;
  late int clientId, masterId;

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = at(4, 10);
    bank = Bank();
    payments = Payments(bank, clock: () => now);
    final handler = createHandler(
      db,
      Config.load(overrides: {'DEV': 'true'}),
      payments: payments,
      clock: () => now,
    );
    client = TestClient(handler);
    other = TestClient(handler);
    master = TestClient(handler);
    clientId = (await client.signIn('901234561'))['id'] as int;
    await other.signIn('901234562');
    masterId = (await master.signIn('901234563', role: 'master'))['id'] as int;
    await master.ok('PUT', '/me/master', {
      'fullName': 'Шерзод Каримов',
      'trades': ['plumber'],
      'experience': 'over9',
      'districts': 'Чиланзар',
      'priceFrom': 150000,
      'hourPrice': 80000,
    });
  });

  Future<int> book({TestClient? by, int day = 5, int hour = 9}) async =>
      (await (by ?? client).ok('POST', '/bookings', {
            'masterId': masterId,
            'task': 'Течёт кран',
            'address': 'Чиланзар, дом 12',
            'day': '2027-01-${'$day'.padLeft(2, '0')}',
            'hour': hour,
          }))['id']
          as int;
  Future<Map<String, dynamic>> see(TestClient app, int id) =>
      app.ok('GET', '/bookings/$id');
  Future<Map<String, dynamic>> act(
    TestClient app,
    int id,
    String action, [
    Object? body,
  ]) => app.ok('POST', '/bookings/$id/$action', body);
  Future<String> refuse(
    TestClient app,
    int id,
    String action, [
    Object? body = const {},
  ]) => app.fail('POST', '/bookings/$id/$action', body);

  /// Мастер на месте. [hours]: сколько окон он взял под работу.
  Future<int> working({List<int>? hours}) async {
    final id = await book();
    await act(master, id, 'accept', hours == null ? null : {'hours': hours});
    now = at(5, 10);
    final code = (await see(client, id))['arrivalCode'];
    await act(master, id, 'arrive', {'code': code});
    return id;
  }

  Map<String, Object?> hourly(
    int minutes, {
    int materials = 0,
    int? price,
    Object? times,
  }) => {
    'pricing': 'hourly',
    'minutes': minutes,
    'hourPrice': ?price,
    'materials': materials,
    'works': ['Поменять кран'],
    'times': ?times,
  };
  Future<int> offer(int id, Map<String, Object?> body) async =>
      (await act(master, id, 'estimate', body))['estimate']['openId'] as int;
  Map<String, Object> yes(int estimate, int total) => {
    'estimateId': estimate,
    'total': total,
    'agreeToPay': true,
  };
  Future<Map<String, dynamic>> agree(int id, int estimate, int total) =>
      act(client, id, 'estimate-accept', yes(estimate, total));

  /// Два часа за 160 000, оплачено.
  Future<int> paid({int materials = 0, int minutes = 120}) async {
    final id = await working();
    final total = 80000 * minutes ~/ 60 + materials;
    await agree(
      id,
      await offer(id, hourly(minutes, materials: materials)),
      total,
    );
    return id;
  }

  Future<List<String>> statuses(int id) async => [
    for (final row in await db.rows(
      "SELECT status FROM payments WHERE booking_id = @id AND kind = 'work' "
      'ORDER BY id',
      {'id': id},
    ))
      row['status'] as String,
  ];

  /// Занятое время записи: «5 9-12», дополнительное «5 12-15 work».
  Future<List<String>> busy(int id) async {
    String time(DateTime time) {
      final local = time.toUtc().add(const Duration(hours: 5));
      return '${local.hour}${local.minute == 0 ? '' : ':${local.minute}'}';
    }

    return [
      for (final row in await db.rows(
        'SELECT kind, starts_at, ends_at, held FROM busy_times '
        'WHERE booking_id = @id ORDER BY starts_at',
        {'id': id},
      ))
        '${dayOf(row['starts_at'] as DateTime).day} '
            '${time(row['starts_at'] as DateTime)}-'
            '${time(row['ends_at'] as DateTime)}'
            '${row['kind'] == 'work' ? ' work' : ''}'
            '${row['held'] as bool ? ' held' : ''}',
    ];
  }

  Future<Map<String, dynamic>> earnings() => master.ok('GET', '/me/earnings');

  group('цена за час', () {
    test('в каталоге, у мастера и по желанию', () async {
      expect(
        (await client.ok('GET', '/masters/$masterId'))['hourPrice'],
        80000,
      );
      final form = {
        'fullName': 'Шерзод',
        'trades': ['plumber'],
        'experience': 'over9',
        'districts': 'Чиланзар',
        'priceFrom': 150000,
      };
      // Старое приложение поля не знает: цена остаётся.
      var me = await master.ok('PUT', '/me/master', form);
      expect(me['master']['hourPrice'], 80000);
      expect(
        await master.fail('PUT', '/me/master', {...form, 'hourPrice': 4999}),
        'hourPrice',
      );
      me = await master.ok('PUT', '/me/master', {...form, 'hourPrice': null});
      expect(me['master']['hourPrice'], isNull);
      // Без неё цену за час называют в самой смете.
      final id = await working();
      expect(await refuse(master, id, 'estimate', hourly(60)), 'hourPrice');
      await offer(id, hourly(60, price: 70000));
    });
  });

  group('смета', () {
    test('только когда мастер на месте, и только он', () async {
      final id = await book();
      expect((await see(master, id))['estimate'], isNull);
      expect(
        await refuse(master, id, 'estimate', hourly(60)),
        'bookingChanged',
      );
      await act(master, id, 'accept');
      expect(
        await refuse(master, id, 'estimate', hourly(60)),
        'bookingChanged',
      );
      now = at(5, 10);
      await act(master, id, 'arrive', {
        'code': (await see(client, id))['arrivalCode'],
      });
      expect(await refuse(client, id, 'estimate', hourly(60)), 'notFound');
      expect(await refuse(other, id, 'estimate', hourly(60)), 'notFound');
      expect(await refuse(other, id, 'estimate-draft', hourly(60)), 'notFound');
      expect((await see(master, id))['actions'], ['finish', 'estimate']);
      expect((await see(client, id))['estimate'], isNull);
    });

    test('черновик считает и ничего не сохраняет', () async {
      final id = await working();
      final draft = await act(master, id, 'estimate-draft', {
        'pricing': 'hourly',
        'minutes': 300,
        'materials': 150000,
      });
      expect(draft, {
        'labor': 400000,
        'materials': 150000,
        'total': 550000,
        'fee': 4000,
        'payout': 546000,
        'hourPrice': 80000,
        'times': [
          {
            'startsAt': at(5, 10).toIso8601String(),
            'endsAt': at(5, 15).toIso8601String(),
          },
        ],
        'endsAt': at(5, 15).toIso8601String(),
        'timeOk': true,
        'missingMinutes': 0,
        'suggested': null,
      });
      expect(await db.rows('SELECT 1 FROM estimates'), isEmpty);
    });

    test('согласие: сумма, комиссия без материалов, деньги ждут', () async {
      final id = await working();
      final estimate = await offer(id, hourly(300, materials: 150000));
      var seen = await see(client, id);
      expect(seen['actions'], [
        'finish',
        'estimate-accept',
        'estimate-change',
        'estimate-decline',
      ]);
      expect(seen['estimate']['turn'], 'client');
      expect(seen['estimate']['main'], isNot(contains('fee')));
      expect(seen['estimate']['main']['total'], 550000);
      expect(
        await refuse(client, id, 'estimate-accept', yes(estimate, 500000)),
        'priceChanged',
      );
      expect(
        await refuse(client, id, 'estimate-accept', {
          'estimateId': estimate,
          'total': 550000,
        }),
        'agreeToPayWork',
      );
      expect(bank.calls, 0);
      await agree(id, estimate, 550000);
      seen = await see(master, id);
      expect(seen['estimate']['main']['status'], 'approved');
      expect(seen['estimate']['main']['payment'], {
        'status': 'paid',
        'amount': 550000,
        'labor': 400000,
        'materials': 150000,
        'returned': 0,
        'paidAt': isNotNull,
        'settledAt': null,
        'isTest': false,
        'fee': 4000,
        'payout': 546000,
      });
      expect(seen['bill']['payment']['payout'], 546000);
      expect(seen['estimate']['approved']['total'], 550000);
      expect(seen['actions'], ['finish', 'extra']);
      expect(bank.balance, 550000);
      // Согласованную не подменить ни запросом, ни в базе.
      expect(
        await refuse(master, id, 'estimate', hourly(60)),
        'bookingChanged',
      );
      for (final change in ['labor = 1', "status = 'replaced'"]) {
        await expectLater(
          db.execute('UPDATE estimates SET $change WHERE id = $estimate'),
          throwsA(isA<ServerException>()),
        );
      }
    });

    test('округление: до целого сума, половина вверх', () async {
      final id = await working();
      for (final (price, minutes, labor, fee) in [
        (50001, 30, 25001, 250),
        (33333, 90, 50000, 500),
        (10010, 300, 50050, 501),
      ]) {
        final draft = await act(
          master,
          id,
          'estimate-draft',
          hourly(minutes, price: price),
        );
        expect((draft['labor'], draft['fee']), (labor, fee));
      }
    });

    test('неверные числа', () async {
      final id = await working();
      for (final (body, error) in [
        (hourly(0), 'estimateTime'),
        (hourly(45), 'estimateTime'),
        (hourly(12030), 'estimateTime'),
        (hourly(60, price: 4000), 'hourPrice'),
        (hourly(60, materials: 100000000), 'workPrice'),
        (hourly(60, materials: -1), 'badRequest'),
        ({...hourly(60), 'works': <String>[]}, 'badRequest'),
        (
          {
            ...hourly(60),
            'works': [' '],
          },
          'badRequest',
        ),
        ({...hourly(60), 'pricing': 'fixed'}, 'badRequest'),
        ({...hourly(60), 'pricing': 'fixed', 'labor': 0}, 'workPrice'),
        ({...hourly(60), 'times': <Object>[]}, 'badRequest'),
      ]) {
        expect(await refuse(master, id, 'estimate', body), error);
      }
    });

    test('новая версия, пока клиент соглашался на старую', () async {
      final id = await working();
      final old = await offer(id, hourly(120));
      final fresh = await offer(id, hourly(180));
      final (status, json) = await client.send(
        'POST',
        '/bookings/$id/estimate-accept',
        yes(old, 160000),
      );
      expect(status, 409);
      expect(json, {'error': 'estimateChanged', 'estimateId': fresh});
      final seen = await see(client, id);
      expect(seen['estimate']['main']['version'], 2);
      expect(seen['estimate']['history'].single['status'], 'replaced');
      await agree(id, fresh, 240000);
      expect(bank.balance, 240000);
    });

    test('одновременно: новая версия и согласие на старую', () async {
      for (var i = 0; i < 5; i++) {
        final id = await working();
        final old = await offer(id, hourly(120));
        final results = await Future.wait([
          client.send(
            'POST',
            '/bookings/$id/estimate-accept',
            yes(old, 160000),
          ),
          master.send('POST', '/bookings/$id/estimate', hourly(180)),
        ]);
        // Списали либо согласованное, либо ничего.
        final isPaid = results.first.$1 == 200;
        expect(results.last.$1, isPaid ? 409 : 200);
        expect(await statuses(id), isPaid ? ['paid'] : isEmpty);
        expect(bank.balance, isPaid ? 160000 : 0);
        bank.charged.clear();
        await db.execute('TRUNCATE bookings CASCADE');
        now = at(4, 10);
      }
    });

    test('просит изменить, повтор и предел версий', () async {
      final id = await working();
      var estimate = await offer(id, hourly(120));
      // Нажали дважды: версия одна.
      expect(await offer(id, hourly(120)), estimate);
      expect(
        await refuse(client, id, 'estimate-change', {'estimateId': estimate}),
        'badRequest',
      );
      final ask = {'estimateId': estimate, 'comment': 'Дорого'};
      await act(client, id, 'estimate-change', ask);
      await act(client, id, 'estimate-change', ask);
      var seen = await see(master, id);
      expect(seen['estimate']['turn'], 'master');
      expect(seen['estimate']['main']['answer'], 'Дорого');
      for (var i = 2; i <= 5; i++) {
        estimate = await offer(id, hourly(30 * i));
      }
      expect(await offer(id, hourly(150)), estimate);
      expect(
        await refuse(master, id, 'estimate', hourly(30)),
        'estimatesLimit',
      );
      // Новой версии не будет: просить её незачем.
      seen = await see(client, id);
      expect(seen['estimate']['versionsLeft'], 0);
      expect(seen['actions'], [
        'finish',
        'estimate-accept',
        'estimate-decline',
      ]);
    });

    test('отказ: визит закрыт, за работу не платят', () async {
      final id = await working();
      final estimate = await offer(id, hourly(120));
      final no = {'estimateId': estimate, 'comment': 'Дорого'};
      final seen = await act(client, id, 'estimate-decline', no);
      await act(client, id, 'estimate-decline', no);
      expect(seen['status'], 'closed');
      expect(seen['closedReason'], 'estimateDeclined');
      expect(seen['actions'], isEmpty);
      expect(seen['estimate']['main']['status'], 'declined');
      expect(await busy(id), isEmpty);
      expect(bank.calls, 0);
      final reliability = await master.ok('GET', '/me/reliability');
      expect((reliability['points'], reliability['total']), (0, 1));
      // Новых заявок это не закрывает.
      now = at(10, 10);
      await book(day: 12);
    });

    test('не ответил за сутки: то же самое', () async {
      final id = await working();
      await offer(id, hourly(120));
      now = at(6, 9, 59, 59);
      expect((await see(client, id))['status'], 'working');
      now = at(6, 10);
      final seen = await see(client, id);
      expect(
        (seen['status'], seen['closedReason']),
        ('closed', 'estimateExpired'),
      );
    });

    test('работу закончили без согласия: дальше обычный счёт', () async {
      final id = await working();
      await offer(id, hourly(120, materials: 40000));
      await act(master, id, 'finish');
      var seen = await see(client, id);
      expect(seen['estimate']['main']['status'], 'billed');
      expect(seen['bill']['price'], 200000);
      expect(seen['actions'], ['work-offer', 'work-pay']);
      // Клиент назвал свою сумму, материалы из неё остаются материалами.
      await act(client, id, 'work-offer', {
        'price': 150000,
        'agreeToPay': true,
      });
      await act(master, id, 'work-accept', {'price': 150000});
      seen = await see(master, id);
      expect(seen['bill']['payment']['fee'], 1100);
      expect(seen['bill']['payment']['status'], 'released');
      expect(seen['acceptance']['by'], 'client');
    });

    test('сметы не было: клиент вводит сумму сам', () async {
      final id = await working();
      for (final action in ['work-pay', 'work-own']) {
        expect(
          await refuse(client, id, action, {
            'price': 200000,
            'agreeToPay': true,
          }),
          'estimateFirst',
        );
      }
      await act(master, id, 'finish');
      expect((await see(client, id))['actions'], contains('work-own'));
      await act(client, id, 'work-own', {'price': 200000, 'agreeToPay': true});
      expect(await statuses(id), ['released']);
      await act(client, id, 'review', {'stars': 2});
    });
  });

  group('списание', () {
    test('нажали пять раз сразу: одно списание', () async {
      final id = await working();
      final estimate = await offer(id, hourly(120));
      final results = await Future.wait([
        for (var i = 0; i < 5; i++)
          client.send(
            'POST',
            '/bookings/$id/estimate-accept',
            yes(estimate, 160000),
          ),
      ]);
      expect(results.map((result) => result.$1), everyElement(200));
      expect((bank.calls, bank.balance), (1, 160000));
      await expectLater(
        db.runTx(
          (tx) => payments.begin(
            tx,
            id,
            1000,
            now,
            kind: PaymentKind.work,
            estimate: estimate,
          ),
        ),
        throwsA(isA<ServerException>()),
      );
    });

    test('сервер упал посередине: время держим, доделает сам', () async {
      final id = await working();
      final estimate = await offer(id, hourly(240));
      bank.loseAnswer = true;
      final seen = await agree(id, estimate, 320000);
      expect(seen['estimate']['main']['paying'], true);
      expect(seen['actions'], isEmpty);
      expect(await busy(id), ['5 9-12', '5 12-14 work held']);
      for (final (app, action, body) in [
        (master, 'finish', null),
        (master, 'estimate', hourly(60)),
        (client, 'work-problem', {'reason': 'Нет'}),
        (client, 'estimate-decline', {'estimateId': estimate}),
      ]) {
        expect(await refuse(app, id, action, body), 'paymentBusy');
      }
      // Срок ответа вышел, но согласились вовремя.
      now = at(6, 10);
      bank.loseAnswer = false;
      await closeOverdue(db, now);
      final fresh = Payments(bank, clock: () => now);
      await Future.wait([for (var i = 0; i < 4; i++) fresh.settle(db)]);
      expect(await statuses(id), ['paid']);
      expect((bank.charged.length, bank.balance), (1, 320000));
      expect(await busy(id), ['5 9-12', '5 12-14 work']);
    });

    test('не прошло: время свободно, можно ещё раз', () async {
      final id = await working();
      final estimate = await offer(id, hourly(240));
      bank.answer = ChargeResult.failed;
      final seen = await agree(id, estimate, 320000);
      expect(seen['estimate']['main']['status'], 'offered');
      expect(seen['estimate']['main']['payment']['status'], 'failed');
      expect(seen['actions'], contains('estimate-accept'));
      expect(await busy(id), ['5 9-12']);
      bank.answer = ChargeResult.paid;
      await agree(id, estimate, 320000);
      expect(await statuses(id), ['failed', 'paid']);
      expect(bank.balance, 320000);
    });
  });

  group('время', () {
    test('долгая работа идёт по рабочим дням, выходные мимо', () async {
      await master.ok('PUT', '/me/schedule', {
        'hours': [
          for (var day = 1; day <= 7; day++) day == 7 ? <int>[] : [9, 12, 15],
        ],
        'daysOff': ['2027-01-07'],
      });
      final id = await working();
      // Вторник с 10 до 18 это 8 часов, среда 9, ещё 3 в пятницу.
      final estimate = await offer(id, hourly(20 * 60));
      expect(await busy(id), ['5 9-12'], reason: 'ещё не согласились');
      await agree(id, estimate, 1600000);
      expect(await busy(id), [
        '5 9-12',
        '5 12-18 work',
        '6 9-18 work',
        '8 9-12 work',
      ]);
      final schedule = await master.ok('GET', '/me/schedule');
      expect(schedule['bookedDays'], [
        '2027-01-05',
        '2027-01-06',
        '2027-01-08',
      ]);
      final slots = await client.ok('GET', '/masters/$masterId/slots');
      expect((slots['busy'] as List).last, {
        'day': '2027-01-08',
        'hours': [9],
      });
      // Закончил раньше: остальное время снова свободно.
      await act(master, id, 'finish');
      expect(await busy(id), isEmpty);
    });

    test('чужую принятую запись не двигаем: мастер выбирает окна', () async {
      final taken = await book(by: other, hour: 12);
      await act(master, taken, 'accept');
      final id = await working();
      final body = hourly(300);
      final draft = await act(master, id, 'estimate-draft', body);
      expect(draft['timeOk'], false);
      final (_, json) = await master.send(
        'POST',
        '/bookings/$id/estimate',
        body,
      );
      expect(json['error'], 'timeBusy');
      expect(json['suggested'], draft['suggested']);
      expect(json['suggested'], [
        {
          'day': '2027-01-05',
          'hours': [9, 15],
        },
      ]);
      // Два часа сегодня и ещё три завтра.
      final times = [
        {
          'day': '2027-01-06',
          'hours': [12],
        },
      ];
      final (_, short) = await master.send(
        'POST',
        '/bookings/$id/estimate',
        hourly(360, times: times),
      );
      expect(short, {'error': 'timeShort', 'minutes': 60});
      await agree(id, await offer(id, hourly(300, times: times)), 400000);
      expect(await busy(id), ['5 9-12', '6 12-15 work']);
      expect(await busy(taken), ['5 12-15']);
    });

    test('заявки на это время получают другое', () async {
      final id = await working();
      final waiting = await book(by: other, hour: 12);
      final estimate = await offer(id, hourly(240));
      expect((await see(other, waiting))['status'], 'pending');
      await agree(id, estimate, 320000);
      final seen = await see(other, waiting);
      expect((seen['status'], seen['move']['reason']), ('moving', 'taken'));
    });

    test('пока клиент думал, окно отдали: платить нельзя', () async {
      final id = await working();
      final waiting = await book(by: other, hour: 12);
      final estimate = await offer(id, hourly(240));
      await act(master, waiting, 'accept');
      expect(
        await refuse(client, id, 'estimate-accept', yes(estimate, 320000)),
        'timeBusy',
      );
      expect(bank.calls, 0);
      final seen = await see(master, id);
      expect(seen['estimate']['turn'], 'master');
      expect(seen['estimate']['main']['timeOk'], false);
      final fresh = await offer(
        id,
        hourly(240, times: seen['estimate']['main']['suggested']),
      );
      await agree(id, fresh, 320000);
      expect(await busy(id), ['5 9-12', '5 15-17 work']);
    });

    test('гонка за окно: достаётся одному', () async {
      for (var i = 0; i < 5; i++) {
        final id = await working();
        final waiting = await book(by: other, hour: 12);
        final estimate = await offer(id, hourly(240));
        final results = await Future.wait([
          client.send(
            'POST',
            '/bookings/$id/estimate-accept',
            yes(estimate, 320000),
          ),
          master.send('POST', '/bookings/$waiting/accept'),
        ]);
        expect(
          results.where((result) => result.$1 == 200),
          hasLength(1),
          reason: '$results',
        );
        expect(bank.balance, results.first.$1 == 200 ? 320000 : 0);
        bank.charged.clear();
        await db.execute('TRUNCATE bookings CASCADE');
        now = at(4, 10);
      }
    });

    test('работа короче, чем думали: лишние окна свободны', () async {
      final id = await working(hours: [9, 12, 15]);
      expect(await busy(id), ['5 9-18']);
      await agree(id, await offer(id, hourly(180)), 240000);
      expect(await busy(id), ['5 9-15']);
    });

    test('согласились позже: время считаем с этой минуты', () async {
      final id = await working();
      final estimate = await offer(id, hourly(120));
      now = at(5, 20);
      await agree(id, estimate, 160000);
      expect(await busy(id), ['5 9-12', '5 20-21 work', '6 9-10 work']);
      final month = await client.ok(
        'GET',
        '/bookings/month?side=client&month=2027-01',
      );
      expect(month['last'], '2027-01-06');
    });

    test('работа перешла на следующий месяц: видна в обоих', () async {
      final id = await paid(minutes: 12000);
      for (final month in ['2027-01', '2027-02']) {
        final seen = await client.ok(
          'GET',
          '/bookings/month?side=client&month=$month',
        );
        expect(seen['items'], hasLength(id > 0 && month == '2027-01' ? 1 : 0));
      }
      await db.execute(
        "UPDATE estimate_times SET ends_at = '2027-02-03 12:00+05' "
        'WHERE id = (SELECT max(id) FROM estimate_times)',
      );
      final seen = await client.ok(
        'GET',
        '/bookings/month?side=client&month=2027-02',
      );
      expect((seen['items'] as List).single['id'], id);
    });

    test('ночь: срок переносится на утро', () async {
      final settings = await Settings.load(db);
      expect(dayDeadline(at(5, 15), 24, settings), at(6, 15));
      expect(dayDeadline(at(5, 20, 59), 24, settings), at(6, 20, 59));
      expect(dayDeadline(at(5, 21), 24, settings), at(7, 10));
      expect(dayDeadline(at(5, 3), 24, settings), at(6, 10));
      expect(dayDeadline(at(5, 8), 24, settings), at(6, 8));
    });
  });

  group('дополнение', () {
    Map<String, Object?> extra({int minutes = 60, int materials = 0}) => {
      'pricing': 'hourly',
      'minutes': minutes,
      'materials': materials,
      'works': ['Ещё вентиль'],
    };
    Future<int> propose(int id, Map<String, Object?> body) async =>
        (await act(master, id, 'extra', body))['estimate']['openId'] as int;

    test('свой платёж, часы сразу после сметы, комиссия отдельно', () async {
      final id = await paid(materials: 50000);
      final more = await propose(id, extra(minutes: 90, materials: 30000));
      await act(client, id, 'estimate-accept', yes(more, 150000));
      await act(client, id, 'estimate-accept', yes(more, 150000));
      expect(await statuses(id), ['paid', 'paid']);
      expect(bank.balance, 360000);
      expect(await busy(id), ['5 9-12', '5 12-13:30 work']);
      final seen = await see(master, id);
      expect(seen['estimate']['approved'], {
        'labor': 280000,
        'materials': 80000,
        'total': 360000,
        'minutes': 210,
        'times': [
          {
            'startsAt': at(5, 10).toIso8601String(),
            'endsAt': at(5, 13, 30).toIso8601String(),
          },
        ],
        'endsAt': at(5, 13, 30).toIso8601String(),
      });
      expect(seen['estimate']['extras'].single['payment']['amount'], 150000);
      // Старому приложению хватает одной строки.
      expect(seen['bill']['payment']['amount'], 360000);
      expect(seen['bill']['payment']['fee'], 2800);
      expect(seen['bill']['payment']['status'], 'paid');
      // После приёмки мастеру уходит всё.
      await act(client, id, 'finish');
      expect(await statuses(id), ['released', 'released']);
      expect((await earnings())['earned'], {
        'amount': 360000,
        'labor': 280000,
        'materials': 80000,
        'travel': 0,
        'fee': 2800,
        'payout': 357200,
      });
      // Отзыв один, вес от работы без материалов.
      await act(client, id, 'review', {'stars': 5});
      final vote = await db.rows(
        'SELECT multiplier::float8 AS m FROM rating_votes '
        "WHERE booking_id = @id AND kind = 'review'",
        {'id': id},
      );
      expect(vote.single['m'], closeTo(1.183216, 1e-6));
    });

    test('только материалы: времени и комиссии нет', () async {
      final id = await paid();
      final more = await propose(id, {
        'pricing': 'fixed',
        'materials': 8000,
        'works': ['Прокладка'],
      });
      await act(client, id, 'estimate-accept', yes(more, 8000));
      expect(await busy(id), ['5 9-12']);
      final seen = await see(master, id);
      expect(seen['estimate']['extras'].single['payment']['fee'], 0);
      expect(
        await refuse(master, id, 'extra', {
          'pricing': 'fixed',
          'works': ['Просто так'],
        }),
        'workPrice',
      );
    });

    test('отказ, молчание и неудача: действует прежняя смета', () async {
      final id = await paid();
      var more = await propose(id, extra());
      await act(client, id, 'estimate-decline', {'estimateId': more});
      var seen = await see(client, id);
      expect(seen['status'], 'working');
      expect(seen['estimate']['approved']['total'], 160000);
      more = await propose(id, extra());
      bank.answer = ChargeResult.failed;
      await act(client, id, 'estimate-accept', yes(more, 80000));
      seen = await see(client, id);
      expect(seen['bill']['payment']['status'], 'paid');
      expect(seen['estimate']['extras'].last['payment']['status'], 'failed');
      expect(await busy(id), ['5 9-12']);
      now = at(6, 10);
      seen = await see(client, id);
      expect(seen['status'], 'working');
      expect(seen['estimate']['extras'].last['status'], 'expired');
      await propose(id, extra());
      // Третье было последним.
      more = (await see(master, id))['estimate']['openId'] as int;
      await act(client, id, 'estimate-decline', {'estimateId': more});
      expect(await refuse(master, id, 'extra', extra()), 'extrasLimit');
      expect(bank.balance, 160000);
    });

    test('закончил, не дождавшись ответа: дополнения нет', () async {
      final id = await paid();
      final more = await propose(id, extra());
      await act(master, id, 'finish');
      expect(
        await refuse(client, id, 'estimate-accept', yes(more, 80000)),
        'bookingChanged',
      );
      final seen = await see(client, id);
      expect(seen['estimate']['extras'].single['status'], 'cancelled');
      expect(bank.balance, 160000);
    });

    test('чужая запись на пути', () async {
      final id = await paid();
      final taken = await book(by: other, hour: 12);
      await act(master, taken, 'accept');
      expect(await refuse(master, id, 'extra', extra()), 'timeBusy');
    });
  });

  group('приёмка', () {
    test('закончил сразу после оплаты: срок от конца времени', () async {
      final id = await paid(minutes: 300);
      await act(master, id, 'finish');
      expect(await statuses(id), ['paid']);
      final seen = await see(client, id);
      expect(seen['acceptance'], {
        'state': 'waiting',
        'acceptBy': at(6, 15).toIso8601String(),
        'at': null,
        'by': null,
      });
      expect(seen['actions'], ['accept-work', 'work-problem']);
      expect(await refuse(client, id, 'review', {'stars': 5}), 'acceptFirst');
      final money = await earnings();
      expect(money['earned']['amount'], 0);
      expect(money['waiting']['labor'], 400000);
      expect((money['items'] as List).single['waiting'], {
        'reason': 'acceptance',
        'until': at(6, 15).toIso8601String(),
      });
      now = at(6, 14, 59, 59);
      await closeOverdue(db, now);
      expect(await statuses(id), ['paid']);
      now = at(6, 16);
      await Future.wait([for (var i = 0; i < 3; i++) closeOverdue(db, now)]);
      expect(await statuses(id), ['released']);
      final done = await see(client, id);
      expect(done['acceptance']['by'], 'auto');
      expect(done['acceptance']['at'], at(6, 15).toIso8601String());
      expect(done['actions'], ['review']);
      // Отзыв считается от приёмки.
      expect(DateTime.parse(done['reviewBy'] as String), at(20, 15));
      expect(
        await refuse(client, id, 'work-problem', {'reason': 'Течёт'}),
        'acceptClosed',
      );
    });

    test('принял сам, повтор не ошибка', () async {
      final id = await paid();
      expect(await refuse(client, id, 'accept-work'), 'bookingChanged');
      await act(master, id, 'finish');
      await act(client, id, 'accept-work');
      await act(client, id, 'accept-work');
      expect(await statuses(id), ['released']);
      expect((await see(client, id))['acceptance']['by'], 'client');
    });

    test('проблема останавливает срок', () async {
      final id = await paid();
      await act(master, id, 'finish');
      final seen = await act(client, id, 'work-problem', {'reason': 'Течёт'});
      expect(seen['acceptance']['state'], 'problem');
      expect(seen['acceptance']['acceptBy'], isNull);
      now = at(20, 10);
      await closeOverdue(db, now);
      expect(await statuses(id), ['disputed']);
      expect(await refuse(client, id, 'accept-work'), 'bookingChanged');
      expect(
        (await earnings())['items'].single['waiting']['reason'],
        'problem',
      );
    });

    test('гонка: принялось само или проблема, но не оба', () async {
      for (var i = 0; i < 5; i++) {
        final id = await paid();
        await act(master, id, 'finish');
        now = at(6, 12);
        final results = await Future.wait([
          closeOverdue(db, now),
          client.send('POST', '/bookings/$id/work-problem', {
            'reason': 'Течёт',
          }),
        ]);
        final isProblem = (results.last as (int, Object?)).$1 == 200;
        expect(await statuses(id), [isProblem ? 'disputed' : 'released']);
        await db.execute('TRUNCATE bookings CASCADE');
        now = at(4, 10);
      }
    });

    test('взял деньги и пропал: сами они ему не уйдут', () async {
      final id = await paid(minutes: 300);
      expect((await see(client, id))['estimate']['unfinished'], false);
      now = at(5, 15);
      var seen = await see(client, id);
      expect(seen['estimate']['unfinished'], true);
      expect(seen['estimate']['stopsAt'], at(12, 15).toIso8601String());
      now = at(12, 14, 59);
      await closeOverdue(db, now);
      expect(await statuses(id), ['paid']);
      now = at(25, 10);
      await Future.wait([for (var i = 0; i < 3; i++) closeOverdue(db, now)]);
      expect(await statuses(id), ['disputed']);
      seen = await see(client, id);
      expect(seen['bill']['problem']['openedBy'], 'system');
      final open = await db.rows('SELECT * FROM open_work_problems');
      expect(open.single['amount'], 400000);
    });

    test('длинную работу через 14 дней не закрываем', () async {
      final id = await paid(minutes: 12000);
      now = at(20, 10);
      await closeOverdue(db, now);
      expect((await see(client, id))['status'], 'working');
      expect(await statuses(id), ['paid']);
    });
  });

  group('возврат', () {
    Future<int> problem({bool withExtra = false}) async {
      final id = await paid(materials: 150000, minutes: 300);
      if (withExtra) {
        final seen = await act(master, id, 'extra', {
          'pricing': 'fixed',
          'labor': 100000,
          'materials': 20000,
          'minutes': 60,
          'works': ['Ещё'],
        });
        await agree(id, seen['estimate']['openId'] as int, 120000);
      }
      await act(client, id, 'work-problem', {'reason': 'Течёт'});
      return id;
    }

    Future<void> resolve(int id, int labor, int materials) =>
        db.execute('SELECT resolve_work_problem($id, $labor, $materials)');

    test('часть: комиссия, заработок и вес пересчитаны', () async {
      final id = await problem();
      for (final (labor, materials) in [(400001, 0), (0, 150001), (-1, 0)]) {
        await expectLater(
          resolve(id, labor, materials),
          throwsA(isA<ServerException>()),
        );
      }
      expect(await statuses(id), ['disputed']);
      await resolve(id, 100000, 0);
      await expectLater(resolve(id, 1, 0), throwsA(isA<ServerException>()));
      bank.refundsBroken = true;
      await payments.settle(db);
      expect(bank.balance, 550000);
      bank.refundsBroken = false;
      now = now.add(const Duration(minutes: 1));
      await Future.wait([for (var i = 0; i < 3; i++) payments.settle(db)]);
      expect(bank.balance, 450000);
      expect(bank.refunded, hasLength(1));
      final seen = await see(master, id);
      expect(seen['status'], 'done');
      expect(seen['acceptance']['state'], 'resolved');
      expect(seen['bill']['problem']['winner'], 'both');
      final payment = seen['bill']['payment'];
      expect(
        (payment['status'], payment['returned'], payment['fee']),
        ('released', 100000, 3000),
      );
      expect(payment['payout'], 447000);
      expect((await earnings())['earned'], {
        'amount': 450000,
        'labor': 300000,
        'materials': 150000,
        'travel': 0,
        'fee': 3000,
        'payout': 447000,
      });
      expect(await busy(id), isEmpty);
      now = at(6, 10);
      await act(client, id, 'review', {'stars': 2});
      final vote = await db.row(
        'SELECT multiplier::float8 AS m FROM rating_votes '
        "WHERE booking_id = @id AND kind = 'review'",
        {'id': id},
      );
      expect(vote!['m'], closeTo(1.224745, 1e-6));
    });

    test('сначала с дополнения: оно целиком, смета частью', () async {
      final id = await problem(withExtra: true);
      await resolve(id, 150000, 20000);
      await payments.settle(db);
      expect(await statuses(id), ['released', 'refunded']);
      expect(bank.balance, 500000);
      final payment = (await see(master, id))['bill']['payment'];
      expect(payment['amount'], 670000);
      expect(payment['returned'], 170000);
      expect(payment['fee'], 3500);
      expect(payment['payout'], 496500);
      expect((await earnings())['earned']['payout'], 496500);
    });

    test('ставка комиссии прежняя, даже если её потом подняли', () async {
      final id = await problem();
      await db.execute("UPDATE settings SET value = 500 WHERE key = 'fee_bps'");
      addTearDown(
        () =>
            db.execute("UPDATE settings SET value = 100 WHERE key = 'fee_bps'"),
      );
      await resolve(id, 100000, 50000);
      expect((await see(master, id))['bill']['payment']['fee'], 3000);
    });

    test('вернули всё: комиссии и отзыва нет', () async {
      final id = await problem(withExtra: true);
      await db.execute("SELECT resolve_work_problem($id, 'client')");
      await payments.settle(db);
      expect(await statuses(id), ['refunded', 'refunded']);
      expect(bank.balance, 0);
      final seen = await see(master, id);
      expect(seen['bill']['problem']['winner'], 'client');
      expect(seen['bill']['payment']['payout'], 0);
      expect(await refuse(client, id, 'review', {'stars': 1}), 'reviewUnpaid');
    });

    test('сумму возврата без решения не вписать', () async {
      await paid();
      await expectLater(
        db.execute('UPDATE payments SET back_labor = 1'),
        throwsA(isA<ServerException>()),
      );
    });
  });

  test('старая предоплата без сметы тоже ждёт приёмки', () async {
    final id = await working();
    await db.runTx(
      (tx) => payments.begin(tx, id, 200000, now, kind: PaymentKind.work),
    );
    await payments.settle(db);
    expect(await statuses(id), ['paid']);
    expect(await refuse(master, id, 'estimate', hourly(60)), 'bookingChanged');
    await act(master, id, 'finish');
    expect(await statuses(id), ['paid']);
    now = at(6, 10);
    await closeOverdue(db, now);
    expect(await statuses(id), ['released']);
    expect(clientId, isPositive);
  });
}
