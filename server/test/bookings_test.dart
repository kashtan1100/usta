import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/payments.dart';
import 'package:usta_server/schedule.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Время в Ташкенте. 4 января 2027 года это понедельник.
DateTime at(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute);

void main() {
  late Pool<void> db;
  late DateTime now;
  late TestClient client, other, master;
  late int masterId;

  const form = {
    'fullName': 'Шерзод Каримов',
    'trades': ['plumber'],
    'experience': 'over9',
    'districts': 'Чиланзар',
    'priceFrom': 150000,
  };
  const work = {
    'title': 'Душевая',
    'category': 'Ванные',
    'image': 'shower',
    'termHours': 120,
    'price': 9000000,
  };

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
    await other.signIn('901234562');
    masterId = (await master.signIn('901234563', role: 'master'))['id'] as int;
    await master.ok('PUT', '/me/master', form);
    await master.ok('POST', '/me/works', work);
  });

  Map<String, Object?> order({String day = '2027-01-05', int hour = 9}) => {
    'masterId': masterId,
    'task': 'Течёт кран',
    'photos': ['before'],
    'address': 'Чиланзар, дом 12',
    'day': day,
    'hour': hour,
  };

  Future<int> book({
    TestClient? by,
    String day = '2027-01-05',
    int hour = 9,
  }) async =>
      (await (by ?? client).ok(
            'POST',
            '/bookings',
            order(day: day, hour: hour),
          ))['id']
          as int;

  Future<int> accepted({String day = '2027-01-05', int hour = 9}) async {
    final id = await book(day: day, hour: hour);
    await master.ok('POST', '/bookings/$id/accept');
    return id;
  }

  Future<List<dynamic>> list(TestClient app) async {
    final response = await app.handler(
      Request(
        'GET',
        Uri.parse('http://localhost:8090/bookings'),
        headers: {'authorization': 'Bearer ${app.token}'},
      ),
    );
    return jsonDecode(await response.readAsString()) as List;
  }

  Future<Map<String, List<dynamic>>> free() async {
    final slots = await other.ok('GET', '/masters/$masterId/slots');
    return {
      for (final day in slots['days'] as List)
        day['day'] as String: day['hours'] as List,
    };
  }

  Future<List<String>> journal(int id) async => [
    for (final row in await db.rows(
      'SELECT kind, actor FROM booking_events WHERE booking_id = @id '
      'ORDER BY id',
      {'id': id},
    ))
      '${row['actor']}: ${row['kind']}',
  ];

  Future<int> noAnswers() async =>
      (await db.row(
            "SELECT count(*)::int AS n FROM rating_events WHERE kind = 'no_answer'",
          ))!['n']
          as int;

  Future<void> schedule({List<List<int>>? hours, List<String>? off}) async {
    final old = await master.ok('GET', '/me/schedule');
    await master.ok('PUT', '/me/schedule', {
      'hours': hours ?? old['hours'],
      'daysOff': off ?? old['daysOff'],
    });
  }

  group('срок ответа', () {
    late Settings settings;
    setUp(() async => settings = await Settings.load(db));

    test('час днём, ночью часы стоят', () {
      expect(settings.answerBy(at(4, 10)), at(4, 11));
      expect(settings.answerBy(at(4, 20)), at(4, 21));
      // 40 минут вечером и 20 утром.
      expect(settings.answerBy(at(4, 20, 20)), at(5, 8, 20));
      expect(settings.answerBy(at(4, 21)), at(5, 9));
      expect(settings.answerBy(at(4, 23, 30)), at(5, 9));
      expect(settings.answerBy(at(5, 0, 30)), at(5, 9));
      expect(settings.answerBy(at(5, 7)), at(5, 9));
    });

    test('не позже начала окна', () async {
      now = at(4, 11, 20);
      final id = await book(day: '2027-01-04', hour: 12);
      final booking = await client.ok('GET', '/bookings/$id');
      expect(DateTime.parse(booking['respondBy'] as String), at(4, 12));
    });
  });

  test('свободное время: прошедшее, занятое, часы, выходные, предел', () async {
    now = at(4, 11, 31);
    var days = await free();
    // До полудня меньше получаса: мастер не успеет ответить.
    expect(days['2027-01-04'], [15, 18]);
    expect(days['2027-01-05'], [9, 12, 15, 18]);
    expect(days.keys.last, '2027-03-05');
    expect(days, hasLength(61));

    await accepted(hour: 12);
    await schedule(
      hours: [
        for (var day = 1; day <= 7; day++) day == 7 ? <int>[] : [9, 12],
      ],
      off: ['2027-01-06'],
    );
    days = await free();
    expect(days['2027-01-04'], isNull);
    expect(days['2027-01-05'], [9]);
    expect(days['2027-01-06'], isNull);
    expect(days['2027-01-07'], [9, 12]);
    expect(days['2027-01-10'], isNull, reason: 'воскресенье');

    for (final (day, hour) in [
      ('2027-01-04', 9),
      ('2027-01-04', 15),
      ('2027-01-06', 9),
      ('2027-01-10', 9),
      ('2027-03-06', 9),
    ]) {
      expect(
        await other.fail('POST', '/bookings', order(day: day, hour: hour)),
        'slotClosed',
      );
    }
    expect(await other.fail('GET', '/masters/999999/slots'), 'notFound');
  });

  test('неправильная заявка', () async {
    for (final change in [
      {'task': ' '},
      {'address': ''},
      {'hour': 10},
      {'day': '2027-02-30'},
      {'day': 'завтра'},
      {
        'photos': ['../secret'],
      },
      {'workId': 999999},
    ]) {
      expect(
        await client.fail('POST', '/bookings', {...order(), ...change}),
        'badRequest',
      );
    }
    expect(
      await client.fail('POST', '/bookings', {...order(), 'masterId': 999999}),
      'notFound',
    );
    expect(await master.fail('POST', '/bookings', order()), 'ownBooking');
    client.token = null;
    expect(await client.fail('POST', '/bookings', order()), 'unauthorized');
  });

  test('двое на одно время сразу: проходят оба, повтор нет', () async {
    final results = await Future.wait([
      for (final app in [client, other, client, other])
        app.send('POST', '/bookings', order()),
    ]);
    expect(results.where((result) => result.$1 == 200), hasLength(2));
    final errors = {
      for (final (status, json) in results)
        if (status != 200) json['error'],
    };
    expect(errors, {'alreadyBooked'});
    expect((await free())['2027-01-05'], contains(9));
  });

  test('принятая запись время занимает, отменённая нет', () async {
    final id = await accepted();
    expect(await other.fail('POST', '/bookings', order()), 'slotTaken');
    expect(await client.fail('POST', '/bookings', order()), 'alreadyBooked');
    await client.ok('POST', '/bookings/$id/cancel');
    await book(by: other);
  });

  test('не больше пяти заявок ждут ответа', () async {
    final results = await Future.wait([
      for (var day = 5; day < 12; day++)
        client.send(
          'POST',
          '/bookings',
          order(day: '2027-01-${'$day'.padLeft(2, '0')}'),
        ),
    ]);
    expect(results.where((result) => result.$1 == 200), hasLength(5));
    expect(
      await client.fail('POST', '/bookings', order(day: '2027-01-20')),
      'tooManyBookings',
    );
    // Мастер ответил: можно ещё.
    final first = (await list(master)).first['id'];
    await master.ok('POST', '/bookings/$first/accept');
    await book(day: '2027-01-20');
  });

  test('мастер принял: код видит только клиент', () async {
    final id = await book();
    expect((await client.ok('GET', '/bookings/$id'))['arrivalCode'], isNull);
    final accepted = await master.ok('POST', '/bookings/$id/accept');
    expect(accepted['side'], 'master');
    expect(accepted['status'], 'accepted');
    expect(accepted['autoAccepted'], false);
    expect(accepted['address'], 'Чиланзар, дом 12');

    final mine = await client.ok('GET', '/bookings/$id');
    final code = mine['arrivalCode'] as String;
    expect(code, matches(r'^\d{4}$'));
    for (final json in [
      accepted,
      await master.ok('GET', '/bookings/$id'),
      (await list(master)).single as Map<String, dynamic>,
    ]) {
      expect(json['arrivalCode'], isNull);
      expect(json['code'], isNull);
    }

    // Второе нажатие не ошибка, а передумать уже нельзя.
    await master.ok('POST', '/bookings/$id/accept');
    expect(
      await master.fail('POST', '/bookings/$id/decline'),
      'bookingChanged',
    );
    expect(await journal(id), ['client: created', 'master: accepted']);
    expect(await noAnswers(), 0);
  });

  test('мастер отказал', () async {
    final id = await book();
    final declined = await master.ok('POST', '/bookings/$id/decline');
    expect(declined['status'], 'declined');
    expect(declined['address'], '');
    expect(await client.fail('POST', '/bookings/$id/cancel'), 'bookingChanged');
    expect(await master.fail('POST', '/bookings/$id/accept'), 'bookingChanged');
    expect(await journal(id), ['client: created', 'master: declined']);
  });

  test('мастер промолчал: заявка закрепилась один раз', () async {
    final id = await book();
    now = at(4, 10, 59);
    expect(await closeOverdue(db, now), 0);
    now = at(4, 11);
    final counts = await Future.wait([
      for (var i = 0; i < 5; i++) closeOverdue(db, now),
    ]);
    expect(counts.reduce((sum, count) => sum + count), 1);

    for (final action in ['accept', 'decline']) {
      expect(
        await master.fail('POST', '/bookings/$id/$action'),
        'answerExpired',
      );
    }
    final booking = await client.ok('GET', '/bookings/$id');
    expect(booking['status'], 'accepted');
    expect(booking['autoAccepted'], true);
    expect(booking['arrivalCode'], isNotNull);
    expect(await journal(id), ['client: created', 'system: auto_accepted']);
    expect(await noAnswers(), 1);
    final rating = await master.ok('GET', '/me');
    expect(rating['master']['noAnswer'], 1);
  });

  test('ответ после срока не проходит, даже если таймер не успел', () async {
    final id = await book();
    now = at(4, 11, 0);
    expect(await master.fail('POST', '/bookings/$id/decline'), 'answerExpired');
    expect(await noAnswers(), 1);
  });

  test('сервер был выключен: сроки закрываются сразу после запуска', () async {
    final id = await book();
    now = at(4, 15);
    final timer = watchOverdue(db, payments: Payments(null), clock: () => now);
    addTearDown(timer.cancel);
    for (var i = 0; i < 50 && await noAnswers() == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(await noAnswers(), 1);
    final event = await db.row(
      "SELECT at FROM booking_events WHERE booking_id = @id AND kind = 'auto_accepted'",
      {'id': id},
    );
    expect(event!['at'], at(4, 11), reason: 'время срока, а не запуска');
  });

  test('клиент отменяет, время освобождается', () async {
    final id = await book();
    expect(await master.fail('POST', '/bookings/$id/cancel'), 'notFound');
    await client.ok('POST', '/bookings/$id/cancel');
    await client.ok('POST', '/bookings/$id/cancel');
    expect(await journal(id), ['client: created', 'client: cancelled']);
    expect((await free())['2027-01-05'], contains(9));

    final second = await book();
    await master.ok('POST', '/bookings/$second/accept');
    await client.ok('POST', '/bookings/$second/cancel');

    final late = await book();
    await master.ok('POST', '/bookings/$late/accept');
    now = at(5, 12);
    expect(await client.fail('POST', '/bookings/$late/cancel'), 'cancelClosed');
    await db.rows("UPDATE bookings SET status = 'working' WHERE id = @id", {
      'id': late,
    });
    now = at(5, 10);
    expect(
      await client.fail('POST', '/bookings/$late/cancel'),
      'bookingChanged',
    );
  });

  test('чужие записи не видны', () async {
    final id = await book();
    expect(await other.fail('GET', '/bookings/$id'), 'notFound');
    for (final action in ['accept', 'decline', 'cancel']) {
      expect(await other.fail('POST', '/bookings/$id/$action'), 'notFound');
    }
    // И сам клиент за мастера не ответит.
    expect(await client.fail('POST', '/bookings/$id/accept'), 'notFound');
    expect(await list(other), isEmpty);
    expect((await list(client)).single['side'], 'client');
    expect((await list(master)).single['side'], 'master');
    other.token = null;
    expect(await other.fail('GET', '/bookings/$id'), 'unauthorized');
  });

  group('расписание', () {
    test('только у мастера, сохраняется', () async {
      expect(await client.fail('GET', '/me/schedule'), 'noMaster');
      var mine = await master.ok('GET', '/me/schedule');
      expect(mine['hours'], List.filled(7, [9, 12, 15, 18]));
      expect(mine['daysOff'], isEmpty);

      final hours = [
        [9],
        <int>[],
        [18],
        <int>[],
        <int>[],
        [12, 15],
        <int>[],
      ];
      await schedule(hours: hours, off: ['2027-01-10', '2027-01-03']);
      mine = await master.ok('GET', '/me/schedule');
      expect(mine['hours'], hours);
      expect(mine['daysOff'], ['2027-01-10'], reason: 'вчера уже не важно');

      await schedule(hours: List.filled(7, [9, 12, 15, 18]), off: []);
      expect(await db.rows('SELECT * FROM master_hours'), isEmpty);
      expect(await db.rows('SELECT * FROM days_off'), isEmpty);

      for (final (body, error) in [
        ({'hours': List.filled(7, <int>[]), 'daysOff': <String>[]}, 'noHours'),
        ({'hours': <int>[], 'daysOff': <String>[]}, 'badRequest'),
        (
          {
            'hours': List.filled(7, [10]),
            'daysOff': <String>[],
          },
          'badRequest',
        ),
        (
          {
            'hours': List.filled(7, [9]),
            'daysOff': ['2028-01-01'],
          },
          'badRequest',
        ),
      ]) {
        expect(await master.fail('PUT', '/me/schedule', body), error);
      }
    });

    test('день с записью выходным не сделать', () async {
      final id = await accepted();
      Future<String> off() => master.fail('PUT', '/me/schedule', {
        'hours': List.filled(7, [9, 12, 15, 18]),
        'daysOff': ['2027-01-05'],
      });
      expect(await off(), 'dayBooked');
      final mine = await master.ok('GET', '/me/schedule');
      expect(mine['bookedDays'], ['2027-01-05']);
      expect(mine['daysOff'], isEmpty);

      await client.ok('POST', '/bookings/$id/cancel');
      await schedule(off: ['2027-01-05']);
      expect(await client.fail('POST', '/bookings', order()), 'slotClosed');
    });

    test('выходной и заявка сразу: на закрытое время не записан', () async {
      final results = await Future.wait([
        client.send('POST', '/bookings', order()),
        master.send('PUT', '/me/schedule', {
          'hours': List.filled(7, [9, 12, 15, 18]),
          'daysOff': ['2027-01-05'],
        }),
      ]);
      expect(results.last.$1, 200);
      // Заявка успела раньше: ей уже подбирают другое время.
      if (results.first.$1 == 200) {
        final id = results.first.$2['id'];
        final booking = await client.ok('GET', '/bookings/$id');
        expect(booking['status'], 'moving');
      } else {
        expect(results.first.$2['error'], 'slotClosed');
      }
    });

    test('свободен на этой неделе', () async {
      Future<bool> isFree() async =>
          (await master.ok('GET', '/masters/$masterId'))['freeThisWeek']
              as bool;
      expect(await isFree(), isTrue);
      // Работает только по вторникам.
      await schedule(
        hours: [
          for (var day = 1; day <= 7; day++) day == 2 ? [9] : <int>[],
        ],
      );
      expect(await isFree(), isTrue);
      await book();
      expect(await isFree(), isTrue, reason: 'заявка время не занимает');
      final first = (await list(master)).first['id'];
      await master.ok('POST', '/bookings/$first/accept');
      expect(await isFree(), isFalse);
      now = at(11, 10);
      expect(await isFree(), isTrue, reason: 'новая неделя');
      now = at(12, 10);
      expect(await isFree(), isFalse, reason: 'вторник уже идёт');
    });
  });
}
