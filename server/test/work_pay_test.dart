import 'dart:math';

import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:usta_server/bookings.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/payments.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Время в Ташкенте. 4 января 2027 года это понедельник.
DateTime at(int day, int hour, [int minute = 0, int second = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute, second);

/// Оплата работы, комиссия, заработок и отзыв после оплаты.
/// Запись в тестах на 5 января, 9–12.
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
    });
  });

  Future<(int, Map<String, dynamic>)> book({
    String day = '2027-01-05',
    TestClient? by,
  }) => (by ?? client).send('POST', '/bookings', {
    'masterId': masterId,
    'task': 'Течёт кран',
    'address': 'Чиланзар, дом 12',
    'day': day,
    'hour': 9,
  });
  Future<Map<String, dynamic>> see(TestClient app, int id) =>
      app.ok('GET', '/bookings/$id');
  Future<Map<String, dynamic>> act(
    TestClient app,
    int id,
    String action, [
    Object? body,
  ]) => app.ok('POST', '/bookings/$id/$action', body);
  Future<String> refuse(TestClient app, int id, String action, Object body) =>
      app.fail('POST', '/bookings/$id/$action', body);

  /// Мастер на месте в назначенный день.
  Future<int> working({int day = 5}) async {
    final text = '2027-01-${'$day'.padLeft(2, '0')}';
    final (_, booking) = await book(day: text);
    final id = booking['id'] as int;
    await act(master, id, 'accept');
    now = at(day, 10);
    final code = (await see(client, id))['arrivalCode'];
    await act(master, id, 'arrive', {'code': code});
    return id;
  }

  Future<int> done({int day = 5}) async {
    final id = await working(day: day);
    await act(master, id, 'finish');
    return id;
  }

  Map<String, Object> sum(int price) => {'price': price, 'agreeToPay': true};
  Future<Map<String, dynamic>> offer(int id, int price) =>
      act(master, id, 'work-offer', {'price': price});
  Future<Map<String, dynamic>> pay(int id, int price) =>
      act(client, id, 'work-pay', sum(price));
  Future<Map> payment(int id, [TestClient? app]) async =>
      (await see(app ?? master, id))['bill']['payment'] as Map;
  Future<List<String>> statuses(int id) async => [
    for (final row in await db.rows(
      "SELECT status FROM payments WHERE booking_id = @id AND kind = 'work' "
      'ORDER BY id',
      {'id': id},
    ))
      row['status'] as String,
  ];

  group('цена и согласие', () {
    test('до прихода счёта нет', () async {
      final (_, booking) = await book();
      final id = booking['id'] as int;
      expect(booking['bill'], isNull);
      expect(
        await refuse(master, id, 'work-offer', {'price': 300000}),
        'bookingChanged',
      );
      await act(master, id, 'accept');
      expect(
        await refuse(client, id, 'work-pay', sum(300000)),
        'bookingChanged',
      );
    });

    test('мастер назвал, клиент заплатил ровно столько', () async {
      final id = await done();
      final offered = await offer(id, 300000);
      expect(offered['bill'], {
        'price': 300000,
        'accepted': false,
        'turn': 'client',
        'offers': [
          {
            'side': 'master',
            'price': 300000,
            'accepted': false,
            'at': isNotNull,
          },
        ],
        'offersLeft': 2,
        'minPrice': 10000,
        'maxPrice': 100000000,
        'openUntil': null,
        'payFrom': null,
        'payBy': at(8, 10).toIso8601String(),
        'overdue': false,
        'payment': null,
        'problem': null,
      });
      expect((await see(client, id))['actions'], ['work-offer', 'work-pay']);
      // Без согласия и с другой суммой не списываем.
      expect(
        await refuse(client, id, 'work-pay', {'price': 300000}),
        'agreeToPayWork',
      );
      expect(await refuse(client, id, 'work-pay', sum(250000)), 'priceChanged');
      expect(bank.calls, 0);
      final paid = await pay(id, 300000);
      expect(paid['actions'], ['review']);
      // Клиенту комиссию не показываем.
      expect(paid['bill']['payment'], isNot(contains('fee')));
      expect(bank.balance, 300000);
      expect(await payment(id), containsPair('status', 'released'));
      expect(await payment(id), containsPair('fee', 3000));
      expect(await payment(id), containsPair('payout', 297000));
      expect(
        await refuse(master, id, 'work-offer', {'price': 400000}),
        'workPaid',
      );
    });

    test('мастер молчит о цене: клиент вводит сам', () async {
      final id = await done();
      await pay(id, 120000);
      expect(await statuses(id), ['released']);
      expect((await see(client, id))['actions'], ['review']);
    });

    test('клиент назвал свою, мастер согласился: списали сразу', () async {
      final id = await done();
      expect(
        await refuse(client, id, 'work-offer', sum(200000)),
        'notYourTurn',
        reason: 'цены ещё нет: можно просто заплатить',
      );
      await offer(id, 300000);
      expect(
        await refuse(client, id, 'work-offer', {'price': 200000}),
        'agreeToPayWork',
      );
      final mine = await act(client, id, 'work-offer', sum(200000));
      expect(mine['bill']['turn'], 'master');
      expect(mine['actions'], isEmpty);
      expect(await refuse(client, id, 'work-pay', sum(200000)), 'notYourTurn');
      final seen = await see(master, id);
      expect(seen['actions'], ['work-offer', 'work-accept']);
      expect(
        await refuse(master, id, 'work-accept', {'price': 300000}),
        'priceChanged',
      );
      await act(master, id, 'work-accept', {'price': 200000});
      await act(master, id, 'work-accept', {'price': 200000});
      expect((bank.calls, bank.balance), (1, 200000));
      expect(await statuses(id), ['released']);
    });

    test('мастер не отвечает: через три дня клиент платит свою', () async {
      final id = await done();
      await offer(id, 90000000);
      await act(client, id, 'work-offer', sum(200000));
      now = at(8, 9, 59, 59);
      expect(await refuse(client, id, 'work-pay', sum(200000)), 'notYourTurn');
      now = at(8, 10);
      expect((await see(client, id))['actions'], ['work-pay']);
      expect(await refuse(client, id, 'work-pay', sum(10000)), 'priceChanged');
      await pay(id, 200000);
      await act(client, id, 'review', {'stars': 1});
    });

    test(
      'мастер называет не больше трёх раз, возразить можно всегда',
      () async {
        final id = await done();
        await offer(id, 300000);
        await offer(id, 300000);
        expect((await see(master, id))['bill']['offersLeft'], 2);
        // Опечатку можно исправить, не дожидаясь ответа.
        await offer(id, 310000);
        await act(client, id, 'work-offer', sum(200000));
        await offer(id, 305000);
        await act(client, id, 'work-offer', sum(210000));
        expect(
          await refuse(master, id, 'work-offer', {'price': 304000}),
          'offersLimit',
        );
        expect((await see(master, id))['actions'], ['work-accept']);
      },
    );

    test('пределы суммы и срок', () async {
      final id = await done();
      for (final price in [9999, 100000001]) {
        final (status, json) = await client.send(
          'POST',
          '/bookings/$id/work-pay',
          sum(price),
        );
        expect(status, 409);
        expect(json, {'error': 'workPrice', 'min': 10000, 'max': 100000000});
      }
      expect(
        await refuse(client, id, 'work-pay', {'price': 1.5}),
        'badRequest',
      );
      now = at(19, 10);
      expect((await see(client, id))['actions'], isEmpty);
      expect(await refuse(client, id, 'work-pay', sum(200000)), 'workClosed');
      expect(
        await refuse(master, id, 'work-offer', {'price': 200000}),
        'workClosed',
      );
    });

    test('чужому нельзя, и стороны не путаются', () async {
      final id = await done();
      for (final action in [
        'work-offer',
        'work-accept',
        'work-pay',
        'work-problem',
      ]) {
        expect(await refuse(other, id, action, sum(200000)), 'notFound');
      }
      expect(await refuse(master, id, 'work-pay', sum(200000)), 'notFound');
      expect(await refuse(client, id, 'work-accept', sum(200000)), 'notFound');
    });

    test('оплаты нет: действий тоже нет, и клиента не блокируем', () async {
      final id = await done();
      await offer(id, 300000);
      final off = TestClient(
        createHandler(
          db,
          Config.load(overrides: {'DEV': 'false'}),
          clock: () => now,
        ),
      )..token = client.token;
      expect((await see(off, id))['actions'], isEmpty);
      expect(
        await refuse(off, id, 'work-pay', sum(300000)),
        'paymentUnavailable',
      );
      now = at(9, 10);
      expect((await book(day: '2027-01-12', by: off)).$1, 200);
    });
  });

  group('списание', () {
    test('нажали пять раз сразу: одно списание', () async {
      final id = await done();
      final results = await Future.wait([
        for (var i = 0; i < 5; i++)
          client.send('POST', '/bookings/$id/work-pay', sum(200000)),
      ]);
      expect(results.map((result) => result.$1), everyElement(200));
      expect((bank.calls, bank.balance), (1, 200000));
      expect(await statuses(id), ['released']);
      await expectLater(
        db.runTx(
          (tx) => payments.begin(tx, id, 1000, now, kind: PaymentKind.work),
        ),
        throwsA(isA<ServerException>()),
      );
    });

    test('сервер упал посередине: доделает, второй раз не спишет', () async {
      final id = await done();
      bank.loseAnswer = true;
      final booking = await pay(id, 200000);
      expect(booking['bill']['payment']['status'], 'charging');
      expect(booking['actions'], isEmpty);
      expect(
        await refuse(master, id, 'work-offer', {'price': 300000}),
        'paymentBusy',
      );
      bank.loseAnswer = false;
      now = now.add(const Duration(minutes: 1));
      // Новый запуск: в памяти ничего нет.
      final fresh = Payments(bank, clock: () => now);
      await Future.wait([for (var i = 0; i < 4; i++) fresh.settle(db)]);
      expect(await statuses(id), ['released']);
      expect((bank.charged.length, bank.balance), (1, 200000));
    });

    test('не прошло: можно ещё раз, сумма не закрепилась', () async {
      final id = await done();
      bank.answer = ChargeResult.failed;
      final booking = await pay(id, 200000);
      expect(booking['bill']['payment']['status'], 'failed');
      expect(booking['bill']['price'], isNull);
      expect(booking['actions'], ['work-pay']);
      expect(await refuse(client, id, 'review', {'stars': 5}), 'reviewUnpaid');
      // Мастер согласился на сумму клиента, а списание не прошло.
      await offer(id, 300000);
      await act(client, id, 'work-offer', sum(250000));
      await act(master, id, 'work-accept', {'price': 250000});
      final seen = await see(client, id);
      expect(
        (seen['bill']['turn'], seen['bill']['accepted']),
        ('client', true),
      );
      bank.answer = ChargeResult.paid;
      await pay(id, 250000);
      expect(await statuses(id), ['failed', 'failed', 'released']);
      expect(bank.balance, 250000);
    });

    test('проезд и работа: свой платёж у каждого', () async {
      await master.ok('PUT', '/me/zones', {
        'zones': [
          {'lat': 39.6, 'lng': 66.9, 'radiusKm': 5},
        ],
        'nearKm': 0,
      });
      final booking = await client.ok('POST', '/bookings', {
        'masterId': masterId,
        'task': 'Кран',
        'address': 'Чиланзар',
        'day': '2027-01-05',
        'hour': 9,
        'lat': 41.28,
        'lng': 69.2,
      });
      final id = booking['id'] as int;
      await act(master, id, 'offer', {'price': 50050});
      await act(client, id, 'accept', {'price': 50050});
      now = at(5, 9);
      final code = (await see(client, id))['arrivalCode'];
      await act(master, id, 'arrive', {'code': code});
      await pay(id, 200000);
      var seen = await see(master, id);
      // 50 050 · 1% = 500,5: половина вверх.
      expect(seen['travel']['payment'], containsPair('fee', 501));
      expect(seen['travel']['payment'], containsPair('status', 'released'));
      expect(seen['bill']['payment'], containsPair('status', 'paid'));
      var money = await master.ok('GET', '/me/earnings');
      expect(money['earned'], {'amount': 50050, 'fee': 501, 'payout': 49549});
      expect(money['waiting'], {
        'amount': 200000,
        'fee': 2000,
        'payout': 198000,
      });
      await act(master, id, 'finish');
      seen = await see(master, id);
      expect(seen['bill']['payment'], containsPair('status', 'released'));
      money = await master.ok('GET', '/me/earnings');
      expect(money['earned'], {
        'amount': 250050,
        'fee': 2501,
        'payout': 247549,
      });
      final item = (money['items'] as List).single as Map;
      expect(item['travel'], containsPair('payout', 49549));
      expect(item['work'], containsPair('payout', 198000));
    });
  });

  group('деньги заранее', () {
    test('ждут конца работы, потом мастеру', () async {
      final id = await working();
      await pay(id, 200000);
      expect(await statuses(id), ['paid']);
      final seen = await see(client, id);
      expect(seen['actions'], ['finish', 'work-problem']);
      await act(master, id, 'finish');
      expect(await statuses(id), ['released']);
      expect(
        await refuse(client, id, 'work-problem', {'reason': 'Течёт'}),
        'bookingChanged',
      );
    });

    test('никто не закрыл: через 14 дней тоже мастеру', () async {
      final id = await working();
      await pay(id, 200000);
      now = at(25, 10);
      await closeOverdue(db, now);
      expect(await statuses(id), ['released']);
      final row = await db.row('SELECT settled_at FROM payments');
      expect(row!['settled_at'], at(19, 10));
      // Отзыв считается от конца работы, а не от оплаты.
      expect(
        DateTime.parse((await see(client, id))['reviewBy'] as String),
        at(33, 10),
      );
    });

    Future<int> problem() async {
      final id = await working();
      await pay(id, 200000);
      expect(
        await refuse(client, id, 'work-problem', {'reason': ' '}),
        'badRequest',
      );
      await act(client, id, 'work-problem', {'reason': 'Ушёл и не вернулся'});
      await act(client, id, 'work-problem', {'reason': 'Ушёл и не вернулся'});
      // Закрыть работу можно, но денег это не отдаёт.
      await act(master, id, 'finish');
      expect(await statuses(id), ['disputed']);
      expect((await see(master, id))['bill']['problem'], {
        'reason': 'Ушёл и не вернулся',
        'winner': null,
      });
      final open = await db.rows('SELECT * FROM open_work_problems');
      expect(open.single['amount'], 200000);
      return id;
    }

    test('проблема, прав клиент: вернули всё, комиссии нет', () async {
      final id = await problem();
      await db.execute("SELECT resolve_work_problem($id, 'client')");
      await payments.settle(db);
      expect(await statuses(id), ['refunded']);
      expect(bank.balance, 0);
      expect(await payment(id), containsPair('fee', 0));
      expect(await payment(id), containsPair('payout', 0));
      final money = await master.ok('GET', '/me/earnings');
      const zero = {'amount': 0, 'fee': 0, 'payout': 0};
      expect(money['earned'], zero);
      expect(money['waiting'], zero);
      expect(await refuse(client, id, 'work-pay', sum(200000)), 'workPaid');
      await expectLater(
        db.execute("SELECT resolve_work_problem($id, 'master')"),
        throwsA(isA<ServerException>()),
      );
    });

    test('проблема, прав мастер: деньги ему', () async {
      final id = await problem();
      await db.execute("SELECT resolve_work_problem($id, 'master')");
      expect(await statuses(id), ['released']);
      expect(bank.balance, 200000);
      expect((await see(client, id))['actions'], ['review']);
    });
  });

  group('комиссия', () {
    test('до целого сума, половина вверх', () async {
      for (final (amount, fee) in [
        (49, 0),
        (50, 1),
        (149, 1),
        (150, 2),
        (10000, 100),
        (100000000, 1000000),
      ]) {
        final row = await db.row('SELECT service_fee(@sum::int) AS fee', {
          'sum': amount,
        });
        expect(row!['fee'], fee, reason: '$amount');
      }
    });

    test('записана при списании, новая на старые платежи не влияет', () async {
      final id = await done();
      await pay(id, 200000);
      await db.execute("UPDATE settings SET value = 500 WHERE key = 'fee_bps'");
      addTearDown(
        () =>
            db.execute("UPDATE settings SET value = 100 WHERE key = 'fee_bps'"),
      );
      expect(await payment(id), containsPair('fee', 2000));
      for (final change in ['fee = 0', "kind = 'travel'", 'amount = 1']) {
        await expectLater(
          db.execute('UPDATE payments SET $change WHERE booking_id = $id'),
          throwsA(isA<ServerException>()),
        );
      }
      now = at(5, 13);
      final next = await done(day: 6);
      await pay(next, 200000);
      expect(await payment(next), containsPair('fee', 10000));
      expect((await master.ok('GET', '/me/earnings'))['feeBps'], 500);
    });
  });

  group('неоплаченный счёт', () {
    Future<String?> blocked() async {
      final (status, json) = await book(day: '2027-01-20');
      if (status == 200) {
        await act(client, json['id'] as int, 'cancel');
        return null;
      }
      return '${json['error']} ${json['bookingId']}';
    }

    test('через три дня новых заявок нет, пока не заплатит', () async {
      final id = await done();
      await offer(id, 300000);
      now = at(8, 9, 59, 59);
      expect(await blocked(), isNull);
      now = at(8, 10);
      expect((await see(client, id))['bill']['overdue'], true);
      expect(await blocked(), 'unpaidWork $id');
      expect((await book(day: '2027-01-21', by: other)).$1, 200);
      await pay(id, 300000);
      expect(await blocked(), isNull);
    });

    test('возразил: не мешаем, новая цена даёт новый срок', () async {
      final id = await done();
      await offer(id, 300000);
      now = at(9, 10);
      expect(await blocked(), 'unpaidWork $id');
      await act(client, id, 'work-offer', sum(200000));
      expect(await blocked(), isNull);
      now = at(10, 10);
      await offer(id, 290000);
      expect(await blocked(), isNull);
      now = at(13, 10);
      expect(await blocked(), 'unpaidWork $id');
    });

    test('цены не было: платить не заставляем', () async {
      await done();
      now = at(15, 10);
      expect(await blocked(), isNull);
    });
  });

  group('отзыв', () {
    test('только после оплаты, срок от оплаты, если она позже', () async {
      final id = await done();
      expect(await refuse(client, id, 'review', {'stars': 5}), 'reviewUnpaid');
      expect((await see(client, id))['reviewBy'], isNull);
      await offer(id, 1000000);
      now = at(20, 10);
      await pay(id, 1000000);
      final seen = await see(client, id);
      expect(DateTime.parse(seen['reviewBy'] as String), at(34, 10));
      now = at(34, 10);
      await act(client, id, 'review', {'stars': 5});
      final review =
          ((await other.ok('GET', '/masters/$masterId/reviews'))['items']
                      as List)
                  .single
              as Map;
      expect((review['paid'], review['large']), (true, true));
      expect('$review', isNot(contains('1000000')));
    });

    /// Отзыв о работе за [amount] сразу в базе. Без суммы: старый.
    Future<int> review(
      int stars, {
      int? amount,
      int? by,
      DateTime? when,
    }) async {
      final row = await db.row(
        '''
        INSERT INTO bookings (client_id, master_id, task, address, starts_at,
          ends_at, status, respond_by, arrival_code)
        VALUES (@client, @master, 'Кран', 'Адрес', @at::timestamptz,
          @at::timestamptz + interval '3 hours', 'done', @at::timestamptz, '1')
        RETURNING id
        ''',
        {'client': by ?? await addUser(db), 'master': masterId, 'at': now},
      );
      final id = row!['id'] as int;
      if (amount != null) {
        await db.rows(
          'INSERT INTO payments (booking_id, kind, provider, amount, fee, '
          "status, created_at, paid_at) VALUES (@id, 'work', 'bank', @amount, "
          "0, 'released', @at::timestamptz, @at::timestamptz)",
          {'id': id, 'amount': amount, 'at': when ?? now},
        );
      }
      await db.rows(
        'INSERT INTO reviews (booking_id, stars, created_at) '
        'VALUES (@id, @stars, @at::timestamptz)',
        {'id': id, 'stars': stars, 'at': when ?? now},
      );
      return id;
    }

    Future<double> multiplier(int id) async =>
        ((await db.row(
              'SELECT multiplier::float8 AS m FROM rating_votes '
              'WHERE booking_id = @id',
              {'id': id},
            ))!['m']
            as double);

    test('вес растёт с суммой, но в пределах', () async {
      for (final (amount, weight) in [
        (10000, 0.5),
        (50000, 0.5),
        (200000, 1.0),
        (800000, 2.0),
        (1000000, sqrt(5)),
        (1800000, 3.0),
        (90000000, 3.0),
      ]) {
        expect(
          await multiplier(await review(5, amount: amount)),
          closeTo(weight, 1e-5),
          reason: '$amount',
        );
      }
      expect(await multiplier(await review(5)), 1, reason: 'старый');
    });

    test('повторные за 180 дней вдвое легче каждый', () async {
      final day = DateTime.utc(2027, 3);
      Future<int> again(int days, {int amount = 200000}) => review(
        5,
        amount: amount,
        by: clientId,
        when: day.add(Duration(days: days)),
      );
      final ids = [
        await again(0),
        await again(1),
        await again(2, amount: 800000),
        await again(181),
        await again(600),
      ];
      expect(
        [for (final id in ids) await multiplier(id)],
        // Перед четвёртым за 180 дней были второй и третий.
        [1, 0.5, 0.5, 0.25, 1],
      );
      // Старый отзыв легче не становится, но следующий с ним уже повторный.
      final old = await review(5, by: clientId, when: day);
      expect(await multiplier(old), 1);
    });

    test('оплата после отзыва веса не меняет', () async {
      final id = await review(5);
      await db.rows(
        'INSERT INTO payments (booking_id, kind, provider, amount, fee, '
        "status, created_at, paid_at) VALUES (@id, 'work', 'bank', 9000000, "
        "0, 'released', @at::timestamptz, @at::timestamptz)",
        {'id': id, 'at': now.add(const Duration(days: 1))},
      );
      expect(await multiplier(id), 1);
    });

    test('рейтинг и delta считают с тем же весом', () async {
      final cheap = await review(1, amount: 50000);
      await review(5, amount: 800000);
      // (1 · 0,5 + 5 · 2) / 2,5
      final seen = await other.ok('GET', '/masters/$masterId');
      expect(seen['rating'], 4.2);
      final page = await master.ok('GET', '/me/rating');
      final item = (page['items'] as List).firstWhere(
        (item) => item['bookingId'] == cheap,
      );
      expect(item['multiplier'], 0.5);
      expect(item['delta'], closeTo(4.2 - 5, 1e-9));
    });
  });

  test('заработок: страницы и чужим нельзя', () async {
    for (var i = 0; i < 21; i++) {
      final id = await addBooking(
        db,
        client: clientId,
        master: masterId,
        day: i,
        status: 'done',
      );
      await db.rows(
        'INSERT INTO payments (booking_id, kind, provider, amount, fee, '
        "status, created_at, paid_at) VALUES (@id, 'work', 'bank', 100000, "
        "1000, 'released', @at::timestamptz, @at::timestamptz)",
        {'id': id, 'at': now},
      );
    }
    var page = await master.ok('GET', '/me/earnings');
    expect(page['items'], hasLength(20));
    expect(page['earned']['payout'], 21 * 99000);
    expect(page['canWithdraw'], false);
    page = await master.ok('GET', '/me/earnings?before=${page['next']}');
    expect(page['items'], hasLength(1));
    expect(page['next'], isNull);
    expect(await client.fail('GET', '/me/earnings'), 'noMaster');
  });

  test('тестовая оплата: сумма на 13 не проходит один раз', () async {
    final test = TestPayments();
    Future<ChargeResult> charge(int amount) =>
        test.charge((key: 'a', bookingId: 1, amount: amount));
    expect(await charge(50013), ChargeResult.failed);
    expect(await charge(50013), ChargeResult.paid);
    expect(await charge(300013), ChargeResult.failed);
  });
}
