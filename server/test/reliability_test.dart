import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/reliability.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Время в Ташкенте. 4 января 2027 года это понедельник.
DateTime at(int day, int hour, [int minute = 0, int second = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute, second);

/// Отказы, уровни и паузы мастера.
void main() {
  late Pool<void> db;
  late DateTime now;
  late TestClient client, other, master;
  late int clientId, masterId;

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

  /// Закрытая заявка сразу в базе. Без [by] от нового клиента.
  Future<int> past(
    String status, {
    int? by,
    String? level,
    String turn = 'master',
    String? event,
    String actor = 'master',
    DateTime? when,
  }) async {
    final row = await db.row(
      '''
      INSERT INTO bookings (client_id, master_id, task, address, starts_at,
        ends_at, status, respond_by, arrival_code, travel_level, turn, no_show_at)
      VALUES (@client, @master, 'Кран', 'Адрес', @at::timestamptz,
        @at::timestamptz + interval '3 hours', @status, @at::timestamptz, '1234',
        @level, @turn, CASE WHEN @status = 'no_show' THEN @at::timestamptz END)
      RETURNING id
      ''',
      {
        'client': by ?? await addUser(db),
        'master': masterId,
        'status': status,
        'level': level,
        'turn': turn,
        'at': when ?? now,
      },
    );
    final id = row!['id'] as int;
    await db.rows(
      'INSERT INTO booking_events (booking_id, kind, actor, at) '
      'VALUES (@id, @kind, @actor, @at::timestamptz)',
      {
        'id': id,
        'kind':
            event ??
            (const {'declined', 'expired'}.contains(status)
                ? status
                : 'accepted'),
        'actor': actor,
        'at': when ?? now,
      },
    );
    return id;
  }

  Future<void> many(int count, String status, {String? level}) async {
    for (var i = 0; i < count; i++) {
      await past(status, level: level);
    }
  }

  Future<void> clear() async {
    await db.execute('DELETE FROM bookings');
    await db.execute('DELETE FROM master_pauses');
  }

  Future<Map<String, dynamic>> me() => master.ok('GET', '/me/reliability');

  Future<(int, Map<String, dynamic>)> book(
    TestClient by, {
    String day = '2027-01-12',
    int hour = 9,
  }) => by.send('POST', '/bookings', {
    'masterId': masterId,
    'task': 'Течёт кран',
    'address': 'Чиланзар, дом 12',
    'day': day,
    'hour': hour,
  });

  group('уровни', () {
    test('границы по очкам и по доле', () async {
      // Сколько отказов и сколько принятых.
      for (final (declined, done, level) in [
        (0, 0, 'ok'),
        (1, 0, 'ok'), // доля 100%, но очко одно
        (2, 5, 'ok'), // 28,6%
        (2, 4, 'warning'), // 33%
        (3, 7, 'warning'), // ровно 30%
        (3, 5, 'warning'), // 37,5%
        (3, 4, 'lowered'), // 42,9%
        (4, 6, 'lowered'), // ровно 40%
        (2, 0, 'warning'), // доля 100%, но очков два
        (4, 0, 'lowered'),
        (5, 4, 'lowered'), // 55,6%
        (6, 4, 'paused'), // ровно 60%
        (5, 3, 'paused'), // 62,5%
      ]) {
        await clear();
        await many(declined, 'declined');
        await many(done, 'done');
        final json = await me();
        expect(json['level'], level, reason: '$declined из ${declined + done}');
        expect(json['points'], declined);
        expect(json['total'], declined + done);
        expect(json['pausedUntil'], level == 'paused' ? isNotNull : isNull);
      }
    });

    test('сколько стоит каждый вид и что не считается', () async {
      Future<double> cost(Future<Object?> Function() add) async {
        await clear();
        await add();
        return ((await me())['points'] as num).toDouble();
      }

      expect(await cost(() => past('declined')), 1);
      expect(await cost(() => past('declined', level: 'inside')), 1);
      expect(await cost(() => past('declined', level: 'near')), 1);
      expect(await cost(() => past('declined', level: 'outside')), 0.5);
      expect(await cost(() => past('declined', level: 'unknown')), 0.5);
      expect(await cost(() => past('expired', level: 'outside')), 1);
      // Промолчал или не заплатил клиент: мастер ответил, заявка в счёте.
      await clear();
      await past(
        'expired',
        level: 'outside',
        turn: 'client',
        event: 'travel_offer',
      );
      var json = await me();
      expect((json['points'], json['total']), (0, 1));
      // Отменил до ответа: мастер ни при чём, её нет совсем.
      await clear();
      await past('cancelled', event: 'cancelled', actor: 'client');
      json = await me();
      expect((json['points'], json['total']), (0, 0));
      // Отменил после: мастер ответил.
      await past('cancelled');
      // Заявка закрепилась сама: это не отказ.
      await past('done', event: 'auto_accepted', actor: 'system');
      json = await me();
      expect((json['points'], json['total']), (0, 2));
      expect(json['items'], isEmpty);
    });

    test('неявка: только подтверждённая, считаются все', () async {
      final id = await past('no_show', by: clientId);
      await past('no_show', by: clientId);
      var json = await me();
      expect((json['points'], json['total']), (0, 2), reason: 'можно спорить');
      await master.ok('POST', '/bookings/$id/dispute', {'reason': 'Был'});
      now = at(6, 10, 0, 1);
      json = await me();
      expect((json['points'], json['total']), (2, 2), reason: 'один спор');
      expect((json['items'] as List).single['kind'], 'no_show');
      for (final (winner, points) in [('master', 2), ('client', 4)]) {
        await db.rows(
          'UPDATE disputes SET winner = @winner, resolved_at = @now::timestamptz',
          {'winner': winner, 'now': now},
        );
        expect((await me())['points'], points);
      }
    });

    test('только последние 30 дней и только после появления правил', () async {
      await past('declined');
      now = now
          .add(const Duration(days: 30))
          .subtract(const Duration(seconds: 1));
      expect((await me())['points'], 1);
      now = now.add(const Duration(seconds: 1));
      expect((await me())['points'], 0);
      now = at(4, 11);
      await db.rows(
        "UPDATE settings SET value = @from WHERE key = 'reliability_from'",
        {'from': at(4, 10, 30).millisecondsSinceEpoch ~/ 1000},
      );
      addTearDown(
        () => db.execute(
          "UPDATE settings SET value = 0 WHERE key = 'reliability_from'",
        ),
      );
      expect((await me())['points'], 0);
    });

    test('сколько осталось до следующего уровня', () async {
      await many(2, 'declined');
      await many(4, 'done');
      var json = await me();
      // 3 из 7 это 42,9%.
      expect(json['next'], {'level': 'lowered', 'declines': 1});
      expect((json['percent'], json['nextPauseDays']), (33, 3));
      await clear();
      json = await me();
      expect(json['next'], {'level': 'warning', 'declines': 2});
      expect(json['percent'], 0);
      await many(20, 'done');
      // n ≥ 0,3 · (20 + n), значит, девять.
      expect((await me())['next'], {'level': 'warning', 'declines': 9});
      expect((await me())['levels'], [
        {'level': 'warning', 'points': 2, 'percent': 30},
        {'level': 'lowered', 'points': 3, 'percent': 40},
        {'level': 'paused', 'points': 5, 'percent': 60},
      ]);
    });
  });

  test('один клиент: в зачёт один отказ, остальных нет и в доле', () async {
    for (var i = 0; i < 10; i++) {
      await past('declined', by: clientId, level: i == 3 ? null : 'outside');
    }
    await past('done', by: clientId);
    final json = await me();
    // Из десяти взяли самый тяжёлый.
    expect((json['level'], json['points'], json['total']), ('ok', 1, 2));
    final items = json['items'] as List;
    expect(items, hasLength(10));
    expect(items.where((item) => item['counted'] == true), hasLength(1));
    expect(items.where((item) => item['reason'] == 'sameClient'), hasLength(9));
    // И в каталоге он не стал «почти всем отказывает».
    await many(3, 'done');
    final seen = await other.ok('GET', '/masters/$masterId');
    expect(seen['acceptsOf10'], 8);
  });

  group('отказ через приложение', () {
    test('заранее говорит цену и уровень, и так и выходит', () async {
      await many(2, 'declined');
      await many(2, 'done');
      final (_, first) = await book(client);
      final (_, second) = await book(client, hour: 12);
      expect(first.containsKey('declineCost'), true);
      expect(first['declineCost'], isNull, reason: 'это сторона клиента');
      Future<Map<String, dynamic>> see(Object? id) =>
          master.ok('GET', '/bookings/$id');
      for (final id in [first['id'], second['id']]) {
        final json = await see(id);
        expect((json['declineCost'], json['declineLevel']), (1, 'lowered'));
        expect(json['declinePauseDays'], isNull);
        // В зоне молчание это согласие: два отказа из пяти.
        expect(json['silence'], {
          'result': 'accepted',
          'cost': 0,
          'level': 'warning',
          'pauseDays': null,
        });
      }
      await master.ok('POST', '/bookings/${first['id']}/decline');
      expect((await me())['level'], 'lowered');
      // Второй отказ тому же человеку уже ничего не стоит.
      expect((await see(second['id']))['declineCost'], 0);
      await master.ok('POST', '/bookings/${second['id']}/decline');
      final json = await me();
      expect((json['points'], json['level']), (3, 'lowered'));
      final closed = await see(second['id']);
      expect((closed['declineCost'], closed['silence']), (null, null));
    });

    test('чем кончится молчание далеко от зоны', () async {
      await many(4, 'declined');
      final (_, booking) = await book(client);
      await db.execute(
        "UPDATE bookings SET travel_level = 'outside' "
        "WHERE id = ${booking['id']}",
      );
      Future<Map<String, dynamic>> see() =>
          master.ok('GET', '/bookings/${booking['id']}');
      final seen = await see();
      expect((seen['declineCost'], seen['declineLevel']), (0.5, 'lowered'));
      final silence = {
        'result': 'expired',
        'cost': 1,
        'level': 'paused',
        'pauseDays': 3,
      };
      expect(seen['silence'], silence);
      // Ждём клиента: молчит не мастер.
      await db.execute("UPDATE bookings SET turn = 'client'");
      final waiting = await see();
      expect((waiting['silence'], waiting['declineCost']), (null, 0.5));
      // Так и выходит.
      await db.execute("UPDATE bookings SET turn = 'master'");
      now = DateTime.parse(seen['respondBy'] as String);
      final json = await me();
      expect((json['level'], json['points']), ('paused', 5));
      expect((await see())['silence'], isNull);
    });

    test('промолчал за пределами зоны: очко, пока его очередь', () async {
      await past('expired', level: 'outside');
      expect((await me())['items'], [
        allOf(
          containsPair('kind', 'silent'),
          containsPair('points', 1),
          containsPair('counted', true),
          containsPair('reason', null),
        ),
      ]);
    });
  });

  group('пауза', () {
    /// Четыре отказа позади, пятый доводит до паузы.
    Future<Map<String, dynamic>> pauseByDecline() async {
      await many(4, 'declined');
      final (status, booking) = await book(client);
      expect(status, 200);
      final seen = await master.ok('GET', '/bookings/${booking['id']}');
      expect((seen['declineLevel'], seen['declinePauseDays']), ('paused', 3));
      await master.ok('POST', '/bookings/${booking['id']}/decline');
      return booking;
    }

    test('новых заявок нет три дня, прежние записи живут', () async {
      final (_, kept) = await book(other, day: '2027-01-05');
      await pauseByDecline();
      final until = now.add(const Duration(days: 3));
      final (status, json) = await book(client);
      expect((status, json['error']), (409, 'masterPaused'));
      expect(DateTime.parse(json['until'] as String), until);

      await master.ok('POST', '/bookings/${kept['id']}/accept');
      final mine = await me();
      expect(mine['level'], 'paused');
      expect(DateTime.parse(mine['pausedUntil'] as String), until);
      expect((mine['points'], mine['total'], mine['next']), (5, 5, null));
      expect(mine['items'], hasLength(5));
      final slots = await other.ok('GET', '/masters/$masterId/slots');
      expect(slots['days'], isEmpty);
      expect(DateTime.parse(slots['pausedUntil'] as String), until);

      now = until.subtract(const Duration(seconds: 1));
      expect((await book(client)).$2['error'], 'masterPaused');
      now = until;
      expect((await book(client)).$1, 200);
      final after = await me();
      expect((after['level'], after['points']), ('ok', 0), reason: 'заново');
      expect(after['nextPauseDays'], 7);
      expect((after['items'] as List).first['reason'], 'beforePause');
    });

    test('сколько из 10 клиент снова видит с пяти новых заявок', () async {
      await many(3, 'done');
      await many(5, 'declined');
      expect((await me())['acceptsOf10'], isNull, reason: 'идёт пауза');
      now = DateTime.parse((await me())['pausedUntil'] as String);
      await many(4, 'done');
      expect((await me())['acceptsOf10'], isNull, reason: 'заявок четыре');
      await past('declined');
      final after = await me();
      expect((after['total'], after['acceptsOf10']), (5, 8));
    });

    test('следующие длиннее, а старые забываются', () async {
      for (final days in [3, 7, 14, 14]) {
        await many(5, 'declined');
        final until = DateTime.parse((await me())['pausedUntil'] as String);
        expect(until.difference(now).inDays, days);
        now = until;
      }
      now = now.add(const Duration(days: 90));
      await many(5, 'declined');
      final until = DateTime.parse((await me())['pausedUntil'] as String);
      expect(until.difference(now).inDays, 3);
    });

    test('считают сразу многие: пауза одна', () async {
      await many(5, 'declined');
      await Future.wait([for (var i = 0; i < 6; i++) startPauses(db, now)]);
      await startPauses(db, now.add(const Duration(seconds: 1)));
      expect(await db.rows('SELECT 1 FROM master_pauses'), hasLength(1));
    });

    test('отказ и новая заявка сразу: после паузы заявок нет', () async {
      for (var i = 0; i < 5; i++) {
        await clear();
        await many(4, 'declined');
        final (_, booking) = await book(client);
        final [_, one, two] = await Future.wait([
          master.send('POST', '/bookings/${booking['id']}/decline'),
          book(other, hour: 12),
          book(client, hour: 15),
        ]);
        for (final (status, json) in [one, two]) {
          expect(status == 200 || json['error'] == 'masterPaused', true);
        }
        expect((await book(other, hour: 18)).$2['error'], 'masterPaused');
        final open = await db.rows(
          "SELECT 1 FROM bookings WHERE status = 'pending'",
        );
        expect(open, hasLength([one, two].where((r) => r.$1 == 200).length));
      }
    });

    test('две заявки сразу на паузе: обе с отказом', () async {
      await pauseByDecline();
      final results = await Future.wait([book(client), book(other, hour: 12)]);
      expect(
        results.map((result) => result.$2['error']),
        everyElement('masterPaused'),
      );
    });

    test('сервер закрывает молчание, и пауза начинается по таймеру', () async {
      await many(5, 'expired', level: 'outside');
      await closeOverdue(db, now);
      await startPauses(db, now);
      expect(await pausedUntil(db, masterId, now), isNotNull);
    });
  });

  test('каталог: кто отказывает, тот ниже, на паузе последний', () async {
    Future<int> add(int stars) async {
      final id = await addMaster(db);
      await db.rows(
        'INSERT INTO works (master_id, title, category, image, term_hours, price) '
        "VALUES (@id, 'Кран', 'Кран', 'sink', 2, 100000)",
        {'id': id},
      );
      final done = await addBooking(
        db,
        client: clientId,
        master: id,
        status: 'done',
      );
      await db.rows(
        'INSERT INTO reviews (booking_id, stars) VALUES (@id, @stars)',
        {'id': done, 'stars': stars},
      );
      return id;
    }

    final own = masterId;
    final paused = await add(5);
    final lowered = await add(4);
    final good = await add(1);
    masterId = lowered;
    await many(3, 'declined');
    masterId = paused;
    await many(5, 'declined');
    masterId = own;
    await startPauses(db, now);
    final response = await other.handler(
      Request('GET', Uri.parse('http://localhost:8090/masters')),
    );
    final list = jsonDecode(await response.readAsString()) as List;
    expect([for (final item in list) item['id']], [good, lowered, paused]);
    expect([for (final item in list) item['listGroup']], [0, 1, 2]);
    expect([for (final item in list) item['paused']], [false, false, true]);
    expect(list.last['freeThisWeek'], false);
    expect(list.first['acceptsOf10'], isNull, reason: 'заявок мало');
    expect(list.last['acceptsOf10'], isNull, reason: 'на паузе');
    // Уровень и очки чужим не отдаём.
    expect((list.last as Map).keys, isNot(contains('points')));
  });

  test('только мастеру', () async {
    expect(await client.fail('GET', '/me/reliability'), 'noMaster');
    client.token = null;
    expect(await client.fail('GET', '/me/reliability'), 'unauthorized');
  });
}
