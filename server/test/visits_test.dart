import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Время в Ташкенте. 4 января 2027 года это понедельник.
DateTime at(int day, int hour, [int minute = 0, int second = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute, second);

/// Приход, завершение, неявка, спор, отзыв и рейтинг.
/// Запись в тестах на 5 января, 9–12.
void main() {
  late Pool<void> db;
  late DateTime now;
  late TestClient client, other, master;
  late int masterId;

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = at(4, 10);
    final handler = createHandler(
      db,
      Config.load(overrides: {'DEV': 'true'}),
      clock: () => now,
    );
    client = TestClient(handler);
    other = TestClient(handler);
    master = TestClient(handler);
    await client.signIn('901234561');
    await client.ok('PATCH', '/me', {'name': 'Нигора'});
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

  Future<int> book({
    TestClient? by,
    String day = '2027-01-05',
    int hour = 9,
    bool accept = true,
  }) async {
    final booking = await (by ?? client).ok('POST', '/bookings', {
      'masterId': masterId,
      'task': 'Течёт кран',
      'address': 'Чиланзар, дом 12',
      'day': day,
      'hour': hour,
    });
    final id = booking['id'] as int;
    if (accept) await master.ok('POST', '/bookings/$id/accept');
    return id;
  }

  Future<Map<String, dynamic>> see(TestClient app, int id) =>
      app.ok('GET', '/bookings/$id');
  Future<String> codeOf(int id) async =>
      (await see(client, id))['arrivalCode'] as String;
  Future<Map<String, dynamic>> arrive(int id) async =>
      master.ok('POST', '/bookings/$id/arrive', {'code': await codeOf(id)});
  Future<List<dynamic>> actions(TestClient app, int id) async =>
      (await see(app, id))['actions'] as List;
  Future<Map<String, dynamic>> profile() =>
      other.ok('GET', '/masters/$masterId');

  Future<List<String>> events(String table, int id) async => [
    for (final row in await db.rows(
      'SELECT kind FROM $table WHERE booking_id = @id ORDER BY id',
      {'id': id},
    ))
      row['kind'] as String,
  ];

  /// Законченная работа.
  Future<int> doneBooking({String day = '2027-01-05', TestClient? by}) async {
    final id = await book(day: day, by: by);
    final code = (await see(by ?? client, id))['arrivalCode'];
    now = at(int.parse(day.substring(8)), 10);
    await master.ok('POST', '/bookings/$id/arrive', {'code': code});
    await master.ok('POST', '/bookings/$id/finish');
    return id;
  }

  /// Клиент сам вводит сумму и платит. С такой суммой вес отзыва ровно 1.
  Future<Map<String, dynamic>> pay(int id) => client.ok(
    'POST',
    '/bookings/$id/work-pay',
    {'price': 200000, 'agreeToPay': true},
  );

  /// Неявка, отмеченная клиентом.
  Future<int> missed({String day = '2027-01-05'}) async {
    final id = await book(day: day);
    now = at(int.parse(day.substring(8)), 12, 30);
    await client.ok('POST', '/bookings/$id/no-show');
    return id;
  }

  group('приход', () {
    test('не раньше чем за час до окна', () async {
      final id = await book();
      final code = await codeOf(id);
      now = at(5, 7, 59, 59);
      expect(await actions(master, id), isEmpty);
      expect(
        await master.fail('POST', '/bookings/$id/arrive', {'code': code}),
        'codeEarly',
      );
      now = at(5, 8);
      expect(await actions(master, id), ['arrive']);
      final booking = await arrive(id);
      expect(booking['status'], 'working');
      expect(booking['arrival'], 'on_time');
      expect(DateTime.parse(booking['arrivedAt'] as String), now);
      expect(booking['actions'], ['finish', 'estimate']);
    });

    test('вовремя до конца окна и ещё 15 минут, потом опоздание', () async {
      final first = await book();
      now = at(5, 12, 15);
      expect((await arrive(first))['arrival'], 'on_time');
      now = at(5, 12, 30);
      final second = await book(day: '2027-01-06');
      now = at(6, 12, 15, 1);
      expect((await arrive(second))['arrival'], 'late');
      expect(await events('rating_events', second), ['late']);
      final json = await profile();
      expect((json['onTime'], json['late']), (1, 1));
    });

    test('повтор ничего не удваивает', () async {
      final id = await book();
      final code = await codeOf(id);
      now = at(5, 9);
      final results = await Future.wait([
        for (var i = 0; i < 4; i++)
          master.send('POST', '/bookings/$id/arrive', {'code': code}),
      ]);
      expect(results.map((result) => result.$1), everyElement(200));
      expect(await events('rating_events', id), ['on_time']);
      expect(await events('booking_events', id), [
        'created',
        'accepted',
        'arrived',
      ]);
    });

    test('пять неверных кодов, пауза, потом пауза длиннее', () async {
      final id = await book();
      final code = await codeOf(id);
      final wrong = code == '0000' ? '1111' : '0000';
      now = at(5, 9);
      Future<(int, Map<String, dynamic>)> guess(String code) =>
          master.send('POST', '/bookings/$id/arrive', {'code': code});

      for (final bad in ['12', 'abcd', '12345']) {
        expect((await guess(bad)).$2['error'], 'badRequest');
      }
      for (var left = 4; left > 0; left--) {
        final (status, json) = await guess(wrong);
        expect(
          (status, json['error'], json['left']),
          (409, 'wrongArrivalCode', left),
        );
      }
      var (status, json) = await guess(wrong);
      expect((status, json['error'], json['wait']), (429, 'codeLocked', 900));
      // И правильный тоже ждёт.
      now = at(5, 9, 14, 59);
      (status, json) = await guess(code);
      expect((json['error'], json['wait']), ('codeLocked', 1));
      expect(await actions(master, id), ['arrive']);

      now = at(5, 9, 15);
      for (var i = 0; i < 5; i++) {
        (status, json) = await guess(wrong);
      }
      expect((json['error'], json['wait']), ('codeLocked', 1800));
      now = at(5, 9, 45);
      expect((await guess(code)).$1, 200);
      expect(
        (await events('booking_events', id)).where((e) => e == 'wrong_code'),
        hasLength(10),
      );
    });

    test('неверные коды сразу: предел не обойти', () async {
      final id = await book();
      final wrong = await codeOf(id) == '0000' ? '1111' : '0000';
      now = at(5, 9);
      final results = await Future.wait([
        for (var i = 0; i < 8; i++)
          master.send('POST', '/bookings/$id/arrive', {'code': wrong}),
      ]);
      expect(
        results.where((r) => r.$2['error'] == 'wrongArrivalCode'),
        hasLength(4),
      );
    });
  });

  group('завершение', () {
    test('мастер закрывает, код нужен обязательно', () async {
      final id = await book();
      now = at(5, 10);
      expect(await master.fail('POST', '/bookings/$id/finish'), 'codeFirst');
      await arrive(id);
      expect(await client.fail('POST', '/bookings/$id/no-show'), 'masterCame');
      final done = await master.ok('POST', '/bookings/$id/finish');
      expect(done['status'], 'done');
      await master.ok('POST', '/bookings/$id/finish');
      await client.ok('POST', '/bookings/$id/finish');
      expect(await events('booking_events', id), [
        'created',
        'accepted',
        'arrived',
        'done',
      ]);
      expect((await profile())['doneCount'], 1);
    });

    test('клиент закрывает за мастера', () async {
      final id = await book();
      now = at(5, 10);
      await arrive(id);
      expect(await actions(client, id), ['finish']);
      expect(
        (await client.ok('POST', '/bookings/$id/finish'))['status'],
        'done',
      );
    });

    test('мастер кода не ввёл: клиент закрывает после окна', () async {
      final id = await book();
      now = at(5, 11, 59, 59);
      expect(await client.fail('POST', '/bookings/$id/finish'), 'finishEarly');
      now = at(5, 12);
      final done = await client.ok('POST', '/bookings/$id/finish');
      expect((done['status'], done['arrival']), ('done', null));
      expect(done['actions'], ['work-pay', 'work-own']);
      expect((await pay(id))['actions'], ['review']);
      expect(await events('rating_events', id), isEmpty);
    });

    test(
      'никто не закрыл: сервер закрывает сам, рейтинг не меняется',
      () async {
        final forgotten = await book();
        final working = await book(day: '2027-01-06');
        now = at(6, 10);
        await arrive(working);
        now = at(7, 11, 59, 59);
        expect(await closeOverdue(db, now), 0);
        now = at(7, 12);
        final counts = await Future.wait([
          for (var i = 0; i < 4; i++) closeOverdue(db, now),
        ]);
        expect(counts.reduce((a, b) => a + b), 1);
        final closed = await see(client, forgotten);
        expect(closed['status'], 'closed');
        expect(closed['actions'], isEmpty);
        expect(await events('booking_events', forgotten), [
          'created',
          'accepted',
          'auto_closed',
        ]);
        expect(await events('rating_events', forgotten), isEmpty);
        expect(
          await client.fail('POST', '/bookings/$forgotten/no-show'),
          'bookingChanged',
        );

        now = at(20, 9, 59);
        expect(await closeOverdue(db, now), 0);
        now = at(25, 10);
        expect(await closeOverdue(db, now), 1);
        final done = await see(client, working);
        expect(done['status'], 'done');
        expect(
          DateTime.parse(done['finishedAt'] as String),
          at(20, 10),
          reason: 'время срока, а не проверки',
        );
        expect(done['actions'], ['work-pay', 'work-own']);
      },
    );
  });

  group('неявка', () {
    test('через полчаса после окна, один раз', () async {
      final id = await book();
      now = at(5, 12, 29, 59);
      expect(await client.fail('POST', '/bookings/$id/no-show'), 'noShowEarly');
      expect(await actions(client, id), ['finish']);
      now = at(5, 12, 30);
      expect(await actions(client, id), ['finish', 'no-show']);
      expect(await master.fail('POST', '/bookings/$id/no-show'), 'notFound');
      final code = await codeOf(id);
      await client.ok('POST', '/bookings/$id/no-show');
      final booking = await client.ok('POST', '/bookings/$id/no-show');
      expect(booking['status'], 'no_show');
      expect(booking['arrivalCode'], isNull);
      expect(await events('rating_events', id), ['no_show']);
      expect((await profile())['rating'], 1);
      // Опоздал даже с кодом: теперь только спор.
      expect(
        await master.fail('POST', '/bookings/$id/arrive', {'code': code}),
        'bookingChanged',
      );
      expect(
        await client.fail('POST', '/bookings/$id/review', {'stars': 1}),
        'notDone',
      );
    });

    test('код и неявка сразу: проходит что-то одно', () async {
      final id = await book();
      final code = await codeOf(id);
      now = at(5, 12, 30);
      final results = await Future.wait([
        client.send('POST', '/bookings/$id/no-show'),
        master.send('POST', '/bookings/$id/arrive', {'code': code}),
      ]);
      expect(results.where((result) => result.$1 == 200), hasLength(1));
      expect(await events('rating_events', id), hasLength(1));
    });
  });

  group('спор', () {
    Future<String> dispute(int id) =>
        master.fail('POST', '/bookings/$id/dispute', {'reason': 'Я приходил'});
    Future<void> open(int id) =>
        master.ok('POST', '/bookings/$id/dispute', {'reason': 'Я приходил'});
    Future<void> resolve(int id, String winner) => db.rows(
      'SELECT resolve_dispute(@id::bigint, @winner)::text',
      {'id': id, 'winner': winner},
    );

    test('пока не решён, на рейтинг не влияет', () async {
      final id = await missed();
      expect((await profile())['rating'], 1);
      expect(
        await master.fail('POST', '/bookings/$id/dispute', {'reason': ' '}),
        'badRequest',
      );
      expect(
        await client.fail('POST', '/bookings/$id/dispute', {'reason': 'Нет'}),
        'notFound',
      );
      await open(id);
      await open(id);
      final json = await profile();
      expect(json['rating'], isNull);
      expect((json['noShow'], json['openDisputes']), (0, 1));
      final booking = await see(client, id);
      expect(booking['dispute'], {'reason': 'Я приходил', 'winner': null});
      final waiting = await db.rows('SELECT * FROM open_disputes');
      expect(waiting.single['client'], 'Нигора');
    });

    test('мастер прав: неявки нет, клиенту запись на будущее', () async {
      final id = await missed();
      await open(id);
      await resolve(id, 'master');
      final json = await profile();
      expect(
        (json['rating'], json['noShow'], json['openDisputes']),
        (null, 0, 0),
      );
      expect(await events('client_events', id), ['false_no_show']);
      await expectLater(resolve(id, 'client'), throwsA(isA<ServerException>()));
    });

    test('клиент прав: хуже, чем не спорить', () async {
      final id = await missed();
      await open(id);
      await resolve(id, 'client');
      final json = await profile();
      expect((json['rating'], json['noShow']), (1, 1));
      expect(await events('rating_events', id), ['no_show', 'dispute_lost']);
      expect(await events('booking_events', id), contains('dispute_lost'));
    });

    test('только двое суток', () async {
      final id = await missed();
      now = at(7, 12, 30);
      expect(await actions(master, id), ['dispute']);
      now = at(7, 12, 30, 1);
      expect(await actions(master, id), isEmpty);
      expect(await dispute(id), 'disputeClosed');
    });

    test('не больше трёх за срок, выигранные не в счёт', () async {
      final ids = [
        for (var day = 5; day < 10; day++) await missed(day: '2027-01-0$day'),
      ];
      // Последние две неявки ещё можно оспорить, первые уже нет.
      await db.rows('UPDATE bookings SET no_show_at = @now::timestamptz', {
        'now': now,
      });
      await open(ids[0]);
      await resolve(ids[0], 'master');
      final results = await Future.wait([
        for (final id in ids.skip(1))
          master.send('POST', '/bookings/$id/dispute', {'reason': 'Я был'}),
      ]);
      expect(results.where((r) => r.$1 == 200), hasLength(3));
      expect(
        results.firstWhere((r) => r.$1 != 200).$2['error'],
        'tooManyDisputes',
      );
    });

    test('поля неявки нет: спорить не о чем', () async {
      final id = await doneBooking();
      expect(await dispute(id), 'bookingChanged');
    });
  });

  group('отзыв', () {
    const review = {
      'stars': 4,
      'text': ' Кран не течёт ',
      'tags': ['clean'],
      'photos': ['faucet'],
    };

    test('только заказчик, только о законченной работе, один раз', () async {
      final id = await book();
      now = at(5, 10);
      expect(
        await client.fail('POST', '/bookings/$id/review', review),
        'notDone',
      );
      await arrive(id);
      expect(
        await client.fail('POST', '/bookings/$id/review', review),
        'notDone',
      );
      await master.ok('POST', '/bookings/$id/finish');
      expect(
        await client.fail('POST', '/bookings/$id/review', review),
        'reviewUnpaid',
      );
      await pay(id);
      for (final app in [master, other]) {
        expect(
          await app.fail('POST', '/bookings/$id/review', review),
          'notFound',
        );
      }
      for (final change in [
        {'stars': 0},
        {'stars': 6},
        {
          'tags': ['лучший'],
        },
        {
          'photos': ['../secret'],
        },
        {'text': 'а' * 1001},
      ]) {
        expect(
          await client.fail('POST', '/bookings/$id/review', {
            ...review,
            ...change,
          }),
          'badRequest',
        );
      }

      final results = await Future.wait([
        for (var i = 0; i < 3; i++)
          client.send('POST', '/bookings/$id/review', review),
      ]);
      expect(results.map((result) => result.$1), everyElement(200));
      expect(
        await client.fail('POST', '/bookings/$id/review', {'stars': 1}),
        'reviewExists',
      );
      final booking = await see(master, id);
      expect(booking['review']['text'], 'Кран не течёт');
      expect(booking['review']['author'], 'Нигора');
      expect(booking['actions'], isEmpty);
      expect(
        (await events('booking_events', id)).where((e) => e == 'reviewed'),
        hasLength(1),
      );
      // (4·1 + 5·0,2) / 1,2
      expect((await profile())['rating'], closeTo(4.17, 1e-9));
    });

    test('две недели после окончания', () async {
      final id = await doneBooking();
      await pay(id);
      now = at(19, 10, 0, 1);
      expect(
        await client.fail('POST', '/bookings/$id/review', review),
        'reviewClosed',
      );
      expect(await actions(client, id), isEmpty);
      now = at(19, 10);
      await client.ok('POST', '/bookings/$id/review', review);
    });

    test('список по страницам и разбивка', () async {
      for (var i = 0; i < 25; i++) {
        final id = await addBooking(
          db,
          client: (await client.ok('GET', '/me'))['id'] as int,
          master: masterId,
          day: i,
          status: 'done',
        );
        await db.rows(
          'INSERT INTO reviews (booking_id, stars, text) '
          'VALUES (@id, @stars, @text)',
          {'id': id, 'stars': i < 5 ? 3 : 5, 'text': '$i'},
        );
      }
      final path = '/masters/$masterId/reviews';
      var page = await other.ok('GET', path);
      expect(page['byStars'], {'3': 5, '5': 20});
      final texts = [for (final r in page['items'] as List) r['text']];
      expect(texts, hasLength(20));
      page = await other.ok('GET', '$path?before=${page['next']}');
      texts.addAll([for (final r in page['items'] as List) r['text']]);
      expect(texts, [for (var i = 24; i >= 0; i--) '$i']);
      expect(page['next'], isNull);
      page = await other.ok('GET', '$path?stars=3');
      expect(page['items'], hasLength(5));
      expect(await other.fail('GET', '$path?before=x'), 'badRequest');
      expect(await other.fail('GET', '/masters/999999/reviews'), 'notFound');
    });
  });

  test('мастер видит, что повлияло на рейтинг', () async {
    final first = await doneBooking();
    await pay(first);
    await client.ok('POST', '/bookings/$first/review', {'stars': 5});
    final second = await missed(day: '2027-01-06');
    var page = await master.ok('GET', '/me/rating');
    var items = page['items'] as List;
    expect(items.map((item) => item['kind']), ['no_show', 'review', 'on_time']);
    // Было бы 5, а стало (5·1,2 + 1·3) / 4,2.
    expect(items[0]['delta'], closeTo(9 / 4.2 - 5, 1e-9));
    expect(items[1]['delta'], greaterThan(0));
    expect(items[0]['clientName'], 'Нигора');

    await master.ok('POST', '/bookings/$second/dispute', {'reason': 'Был'});
    page = await master.ok('GET', '/me/rating');
    items = page['items'] as List;
    expect(
      (items[0]['counted'], items[0]['disputed'], items[0]['delta']),
      (false, true, null),
    );
    // Следующая страница начинается сразу после указанного события.
    page = await master.ok('GET', '/me/rating?before=$second-no_show');
    expect((page['items'] as List).map((i) => i['kind']), [
      'review',
      'on_time',
    ]);
    expect(await master.fail('GET', '/me/rating?before=1;drop'), 'badRequest');
    // У кого анкеты нет, у того и событий нет.
    expect((await client.ok('GET', '/me/rating'))['items'], isEmpty);
  });

  test('новое правило рейтинга это строка в таблице', () async {
    final id = await doneBooking();
    await db.rows(
      "INSERT INTO rating_rules VALUES ('clean', 5, 1, true, 'Убрал за собой')",
    );
    addTearDown(() async {
      await db.rows("DELETE FROM rating_events WHERE kind = 'clean'");
      await db.rows("DELETE FROM rating_rules WHERE kind = 'clean'");
    });
    await db.rows(
      'INSERT INTO rating_events (master_id, booking_id, kind) '
      "VALUES (@master, @id, 'clean')",
      {'master': masterId, 'id': id},
    );
    final page = await master.ok('GET', '/me/rating');
    expect([
      for (final item in page['items'] as List) item['about'],
    ], contains('Убрал за собой'));
  });

  test('поздняя отмена записывается, но ни на что не влияет', () async {
    final early = await book();
    now = at(5, 6, 59, 59);
    await client.ok('POST', '/bookings/$early/cancel');
    expect(await events('client_events', early), isEmpty);
    final late = await book(hour: 12);
    now = at(5, 10);
    await client.ok('POST', '/bookings/$late/cancel');
    await client.ok('POST', '/bookings/$late/cancel');
    expect(await events('client_events', late), ['late_cancel']);
    // Мастер ещё не ответил: он ничего и не планировал.
    final waiting = await book(hour: 15, accept: false);
    now = at(5, 10, 59);
    await client.ok('POST', '/bookings/$waiting/cancel');
    expect(await events('client_events', waiting), isEmpty);
    await book(hour: 18);
  });

  test('чужому ничего нельзя', () async {
    final id = await book();
    now = at(5, 12, 30);
    for (final action in ['arrive', 'finish', 'no-show', 'dispute', 'review']) {
      expect(
        await other.fail('POST', '/bookings/$id/$action', {
          'code': '0000',
          'reason': 'Был',
          'stars': 1,
        }),
        'notFound',
      );
    }
    expect(await client.fail('POST', '/bookings/$id/arrive', {}), 'notFound');
    final json = await other.ok('GET', '/bookings/history?side=client');
    expect(json['items'], isEmpty);
    other.token = null;
    for (final path in [
      '/bookings/history?side=client',
      '/bookings/month?side=client&month=2027-01',
      '/me/rating',
    ]) {
      expect(await other.fail('GET', path), 'unauthorized');
    }
  });

  test('календарь и история', () async {
    final done = await doneBooking();
    await pay(done);
    await client.ok('POST', '/bookings/$done/review', {'stars': 5});
    final cancelled = await book(day: '2027-01-08');
    await client.ok('POST', '/bookings/$cancelled/cancel');
    final next = await book(day: '2027-02-01');

    var month = await client.ok(
      'GET',
      '/bookings/month?side=client&month=2027-01',
    );
    expect(
      [for (final b in month['items'] as List) b['id']],
      [done, cancelled],
    );
    expect((month['first'], month['last']), ('2027-01-05', '2027-02-01'));
    month = await master.ok('GET', '/bookings/month?side=master&month=2027-02');
    expect((month['items'] as List).single['id'], next);
    expect((month['items'] as List).single['arrivalCode'], isNull);
    month = await master.ok('GET', '/bookings/month?side=client&month=2027-02');
    expect(month['items'], isEmpty);
    expect(month['first'], isNull);

    var history = await master.ok('GET', '/bookings/history?side=master');
    expect(
      [for (final b in history['items'] as List) b['id']],
      [cancelled, done],
    );
    final last = (history['items'] as List).last as Map;
    expect((last['clientName'], last['review']['stars']), ('Нигора', 5));
    history = await master.ok('GET', '/bookings/history?side=master&done=true');
    expect((history['items'] as List).single['id'], done);
    history = await master.ok(
      'GET',
      '/bookings/history?side=master&before=$cancelled',
    );
    expect((history['items'] as List).single['id'], done);

    for (final path in [
      '/bookings/history',
      '/bookings/history?side=admin',
      '/bookings/history?side=client&before=abc',
      '/bookings/month?side=client&month=2027-13',
      '/bookings/month?side=client',
    ]) {
      expect(await client.fail('GET', path), 'badRequest');
    }
  });

  test(
    'список: по 20 закрытых с каждой стороны, служебных полей нет',
    () async {
      final id = await book();
      final response = await client.handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8090/bookings'),
          headers: {'authorization': 'Bearer ${client.token}'},
        ),
      );
      final list = jsonDecode(await response.readAsString()) as List;
      expect(list.single['id'], id);
      expect(
        (list.single as Map).keys.where((key) => '$key'.contains('_')),
        isEmpty,
      );
      expect(
        DateTime.parse(list.single['onTimeUntil'] as String),
        at(5, 12, 15),
      );
    },
  );
}
