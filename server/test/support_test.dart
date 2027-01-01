import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/files.dart';
import 'package:usta_server/server.dart';
import 'package:usta_server/staff.dart';

import 'helpers.dart';

void main() {
  late Pool<void> db;
  late Directory folder;
  late Handler handler;
  late Files files;
  late DateTime now;
  late TestClient client, other, aziz, bahrom, admin;
  late int clientId, azizId, bahromId, adminId;

  setUpAll(() async {
    db = await openTestDatabase();
    folder = await Directory.systemTemp.createTemp('usta_support_test');
  });
  tearDownAll(() async {
    await db.close();
    await folder.delete(recursive: true);
  });
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = DateTime.utc(2027, 1, 4, 5);
    final config = Config.load(
      overrides: {'DEV': 'true', 'FILES_DIR': folder.path},
    );
    files = Files(db, config, clock: () => now);
    handler = createHandler(db, config, files: files, clock: () => now);
    Future<(TestClient, int)> enter(String phone) async {
      final who = TestClient(handler);
      return (who, (await who.signIn(phone))['id'] as int);
    }

    (client, clientId) = await enter('901234561');
    (other, _) = await enter('901234562');
    (aziz, azizId) = await enter('901234563');
    (bahrom, bahromId) = await enter('901234564');
    (admin, adminId) = await enter('901234565');
    await addStaff(db, azizId, StaffRole.moderator);
    await addStaff(db, bahromId, StaffRole.moderator);
    await addStaff(db, adminId, StaffRole.admin);
    await db.rows("UPDATE staff SET name = 'Азиз' WHERE user_id = @id", {
      'id': azizId,
    });
  });

  var keys = 0;
  Map<String, Object?> text(String text) => {'key': 'k${keys++}', 'text': text};

  Future<int> create(
    TestClient who, {
    String topic = 'other',
    int? booking,
    String side = 'client',
    List<String> photos = const [],
  }) async {
    final json = await who.ok('POST', '/support/tickets', {
      ...text('Помогите'),
      'side': side,
      'topic': topic,
      'bookingId': ?booking,
      'photos': photos,
    });
    return json['ticket']['id'] as int;
  }

  String mine(int id, String end) => '/support/tickets/$id/$end';
  String desk(int id, [String end = '']) =>
      '/staff/support/tickets/$id${end.isEmpty ? '' : '/$end'}';
  Future<List<int>> queue(TestClient who, String list) async => [
    for (final item in (await who.ok(
      'GET',
      '/staff/support/tickets?list=$list',
    ))['items'])
      item['id'] as int,
  ];
  Future<int> lastOf(int id) async =>
      (await aziz.ok('GET', desk(id)))['ticket']['last']['id'] as int;
  Future<Map<String, dynamic>> answer(
    TestClient who,
    int id,
    String words,
  ) async => who.ok('POST', desk(id, 'messages'), {
    ...text(words),
    'seen': await lastOf(id),
  });

  Future<String> upload(TestClient who) async {
    final image = Image(width: 40, height: 30);
    final response = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost:8090/files?kind=support'),
        headers: {'authorization': 'Bearer ${who.token}'},
        body: encodeJpg(image),
      ),
    );
    final json = jsonDecode(await response.readAsString());
    expect(response.statusCode, 200, reason: '$json');
    return json['file'] as String;
  }

  Future<int> open(TestClient? who, String path) async {
    final response = await handler(
      Request(
        'GET',
        Uri.parse('http://localhost:8090$path'),
        headers: {if (who != null) 'authorization': 'Bearer ${who.token}'},
      ),
    );
    if (response.statusCode == 200) {
      final bytes = await response.read().expand((part) => part).toList();
      expect(decodeJpg(Uint8List.fromList(bytes)), isNotNull);
      expect(response.headers['cache-control'], contains('no-store'));
    }
    return response.statusCode;
  }

  test('от обращения до ответа, закрытия и снова', () async {
    final id = await create(client, topic: 'payment');
    var ticket = (await client.ok('GET', '/support/tickets'))['items'][0];
    expect(ticket, containsPair('state', 'support'));
    expect(ticket, containsPair('agent', null));
    expect(ticket['last'], containsPair('mine', true));

    expect(await queue(aziz, 'new'), [id]);
    await aziz.ok('POST', desk(id, 'take'));
    expect(await queue(aziz, 'new'), isEmpty);
    expect(await queue(aziz, 'mine'), [id]);
    expect(await queue(bahrom, 'others'), [id]);

    final sent = await answer(aziz, id, 'Проверяю');
    expect(sent['ticket'], containsPair('state', 'user'));
    expect(sent['ticket'], containsPair('waitingSince', null));
    final list = await client.ok('GET', '/support/tickets');
    ticket = list['items'][0];
    expect((list['unread'], ticket['unread']), (1, 1));
    expect((ticket['state'], ticket['agent']), ('user', 'Азиз'));
    expect(ticket['last'], containsPair('agent', 'Азиз'));
    expect(ticket['last'], containsPair('key', null));

    await client.ok('POST', mine(id, 'read'), {'upTo': ticket['last']['id']});
    expect((await client.ok('GET', '/support/tickets'))['unread'], 0);

    await aziz.ok('POST', desk(id, 'close'), {'seen': await lastOf(id)});
    ticket = (await client.ok('GET', mine(id, 'messages')))['ticket'];
    expect((ticket['state'], ticket['closedBy']), ('closed', 'staff'));
    expect(await queue(aziz, 'closed'), [id]);

    // Ответ открывает закрытое, сотрудник прежний.
    final again = await client.ok('POST', mine(id, 'messages'), text('Ещё'));
    expect(again['ticket'], containsPair('state', 'support'));
    expect(again['ticket'], containsPair('closedAt', null));
    expect(await queue(aziz, 'mine'), [id]);

    await client.ok('POST', mine(id, 'close'));
    await client.ok('POST', mine(id, 'close'));
    final events = (await aziz.ok('GET', desk(id)))['events'] as List;
    expect(
      [for (final event in events) (event['kind'], event['by'])],
      [('take', 'Азиз'), ('close', 'Азиз'), ('reopen', null), ('close', null)],
    );
  });

  test('двое не возьмут одно обращение', () async {
    final id = await create(client);
    final results = await Future.wait([
      for (final who in [aziz, bahrom, admin])
        who.send('POST', desk(id, 'take')),
    ]);
    expect(results.where((r) => r.$1 == 200), hasLength(1));
    for (final (status, json) in results.where((r) => r.$1 != 200)) {
      expect((status, json['error']), (409, 'ticketTaken'));
      expect(json['name'], isNotEmpty);
    }
    final winner = [
      aziz,
      bahrom,
      admin,
    ][results.indexWhere((r) => r.$1 == 200)];
    await winner.ok('POST', desk(id, 'take'));
    final events = (await winner.ok('GET', desk(id)))['events'] as List;
    expect(events, hasLength(1));
  });

  test('повтор после обрыва второго не создаёт', () async {
    final body = {
      'key': 'one',
      'text': 'Помогите',
      'side': 'client',
      'topic': 'app',
      'photos': [await upload(client)],
    };
    final both = await Future.wait([
      client.ok('POST', '/support/tickets', body),
      client.ok('POST', '/support/tickets', body),
    ]);
    final id = both.first['ticket']['id'] as int;
    expect(both.last['ticket']['id'], id);
    final message = text('Ау');
    await client.ok('POST', mine(id, 'messages'), message);
    await client.ok('POST', mine(id, 'messages'), message);
    await aziz.ok('POST', desk(id, 'take'));
    final reply = {...text('Тут'), 'seen': await lastOf(id)};
    await aziz.ok('POST', desk(id, 'messages'), reply);
    await client.ok('POST', mine(id, 'close'));
    // Уже закрыто, а ответ дошёл раньше: это не отказ.
    await aziz.ok('POST', desk(id, 'messages'), reply);
    final items = (await client.ok('GET', mine(id, 'messages')))['items'];
    expect(
      [for (final item in items) item['text']],
      ['Помогите', '', 'Ау', 'Тут'],
    );
  });

  test('чужое обращение и запись не видны', () async {
    final id = await create(client);
    final outsiders = <(String, String, Object?)>[
      ('GET', mine(id, 'messages'), null),
      ('POST', mine(id, 'messages'), text('Я')),
      ('POST', mine(id, 'read'), {'upTo': 1}),
      ('POST', mine(id, 'close'), null),
    ];
    for (final (method, path, body) in outsiders) {
      expect(await other.fail(method, path, body), 'notFound');
      expect(
        await TestClient(handler).fail(method, path, body),
        'unauthorized',
      );
    }
    for (final (method, path) in [
      ('GET', '/staff/support/tickets'),
      ('GET', '/staff/support/agents'),
      ('GET', desk(id)),
      ('GET', desk(id, 'messages')),
      for (final action in [
        'take', 'transfer', 'messages', 'notes', 'close', 'read', //
      ])
        ('POST', desk(id, action)),
    ]) {
      expect(await client.fail(method, path), 'staffOnly', reason: path);
    }

    final master = await addMaster(db);
    final booking = await addBooking(db, client: clientId, master: master);
    for (final (who, side) in [(other, 'client'), (client, 'master')]) {
      expect(
        await who.fail('POST', '/support/tickets', {
          ...text('Моя'),
          'side': side,
          'topic': 'booking',
          'bookingId': booking,
        }),
        'notFound',
      );
    }
    final own = await create(client, topic: 'booking', booking: booking);
    final details = await aziz.ok('GET', desk(own));
    expect(details['booking'], containsPair('id', booking));
    expect(details['booking'], containsPair('openDispute', false));
    expect(details['others'], [containsPair('id', id)]);
  });

  test('заметки и передачи человеку не видны', () async {
    final id = await create(client);
    await aziz.ok('POST', desk(id, 'take'));
    await aziz.ok('POST', desk(id, 'notes'), text('Грубит'));
    final photo = await upload(aziz);
    await aziz.ok('POST', desk(id, 'notes'), {'key': 'p', 'photo': photo});
    await aziz.ok('POST', desk(id, 'transfer'), {
      'to': bahromId,
      'note': 'Секрет',
    });
    final seen = jsonEncode([
      await client.ok('GET', '/support/tickets'),
      await client.ok('GET', mine(id, 'messages')),
    ]);
    for (final word in ['Грубит', 'Секрет', photo, 'internal', 'assignee']) {
      expect(seen, isNot(contains(word)));
    }
    expect((await client.ok('GET', '/support/tickets'))['unread'], 0);
    expect(await open(client, '/support/files/$photo/l'), 404);
    expect(await open(bahrom, '/support/files/$photo/l'), 200);

    final messages = (await bahrom.ok('GET', desk(id, 'messages')))['items'];
    expect(
      [for (final item in messages) (item['from'], item['internal'])],
      [('user', false), ('staff', true), ('staff', true), ('staff', true)],
    );
  });

  test('фото открывают только хозяин и сотрудники', () async {
    final photo = await upload(client);
    final id = await create(client, photos: [photo]);
    expect(await open(client, '/support/files/$photo/s'), 200);
    expect(await open(aziz, '/support/files/$photo/l'), 200);
    expect(await open(other, '/support/files/$photo/l'), 404);
    expect(await open(null, '/support/files/$photo/l'), 401);
    // По обычному адресу закрытого фото нет.
    expect(await open(client, '/files/$photo/l'), 404);
    // Чужое фото к своему обращению не приложить.
    expect(
      await other.fail('POST', '/support/tickets', {
        ...text('Украл'),
        'side': 'client',
        'topic': 'other',
        'photos': [photo],
      }),
      'notFound',
    );
    // Ничьё через сутки пропадает, отправленное остаётся.
    final lost = await upload(client);
    now = now.add(const Duration(days: 2));
    await files.clean();
    expect(File('${folder.path}/private/$lost-l.jpg').existsSync(), isFalse);
    expect(await open(client, '/support/files/$photo/l'), 200);
    expect(
      (await client.ok('GET', mine(id, 'messages')))['items'],
      hasLength(2),
    );
  });

  test('отвечает только тот, кто взял', () async {
    final id = await create(client);
    Map<String, Object?> reply() => {...text('Ответ'), 'seen': 1 << 40};
    expect(
      await aziz.fail('POST', desk(id, 'messages'), reply()),
      'ticketNotMine',
    );
    await aziz.ok('POST', desk(id, 'take'));
    for (final (action, body) in [
      ('messages', reply()),
      ('close', {'seen': 1 << 40}),
      ('transfer', {'to': adminId}),
    ]) {
      expect(
        await bahrom.fail('POST', desk(id, action), body),
        'ticketNotMine',
      );
    }
    // Админ забирает и чужое: сотрудник заболел.
    await admin.ok('POST', desk(id, 'transfer'), {'to': bahromId});
    expect(
      await aziz.fail('POST', desk(id, 'messages'), reply()),
      'ticketNotMine',
    );
    final counts = (await bahrom.ok('GET', '/staff/support/tickets'))['counts'];
    expect(counts, {'new': 0, 'mine': 1, 'mineUnread': 1});
    await bahrom.ok('POST', desk(id, 'read'), {'upTo': await lastOf(id)});
    expect(
      (await bahrom.ok('GET', '/staff/support/tickets'))['counts'],
      containsPair('mineUnread', 0),
    );
    // Обратно в очередь, повтор не ошибка.
    await bahrom.ok('POST', desk(id, 'transfer'), {'to': null});
    await bahrom.ok('POST', desk(id, 'transfer'), {'to': null});
    expect(await queue(aziz, 'new'), [id]);

    await aziz.ok('POST', desk(id, 'take'));
    expect(
      await aziz.fail('POST', desk(id, 'transfer'), {'to': clientId}),
      'notFound',
    );
    await client.ok('POST', mine(id, 'close'));
    expect(
      await aziz.fail('POST', desk(id, 'messages'), reply()),
      'ticketClosed',
    );
    await bahrom.ok('POST', desk(id, 'notes'), text('На память'));
  });

  test('человек написал, пока сотрудник отвечал', () async {
    final id = await create(client);
    await aziz.ok('POST', desk(id, 'take'));
    final seen = await lastOf(id);
    final late = await client.ok('POST', mine(id, 'messages'), text('И ещё'));
    expect(
      await aziz.fail('POST', desk(id, 'close'), {'seen': seen}),
      'ticketChanged',
    );
    final sent = await aziz.ok('POST', desk(id, 'messages'), {
      ...text('Готово'),
      'seen': seen,
    });
    expect(sent['ticket'], containsPair('state', 'support'));
    expect(sent['ticket'], containsPair('unread', 1));
    await aziz.ok('POST', desk(id, 'close'), {'seen': late['message']['id']});
  });

  test('сняли с роли: обращения снова новые', () async {
    final id = await create(client);
    await aziz.ok('POST', desk(id, 'take'));
    await answer(aziz, id, 'Сейчас');
    await db.rows('UPDATE staff SET removed_at = now() WHERE user_id = @id', {
      'id': azizId,
    });
    expect(await aziz.fail('GET', desk(id)), 'staffOnly');
    expect(await queue(bahrom, 'new'), [id]);
    final page = await client.ok('GET', mine(id, 'messages'));
    expect(page['ticket'], containsPair('agent', null));
    expect(page['items'].last, containsPair('agent', 'Азиз'));
    await bahrom.ok('POST', desk(id, 'take'));
    expect(await queue(bahrom, 'mine'), [id]);
  });

  test('своё дело сотруднику закрыто', () async {
    final master = await addMaster(db);
    final booking = await addBooking(db, client: clientId, master: master);
    await db.rows('UPDATE bookings SET client_id = @c WHERE id = @id', {
      'c': azizId,
      'id': booking,
    });
    await addStaff(db, master, StaffRole.moderator);
    final own = await create(aziz, topic: 'work', booking: booking);
    for (final action in ['', 'messages']) {
      expect(await aziz.fail('GET', desk(own, action)), 'ownCase');
    }
    expect(await aziz.fail('POST', desk(own, 'take')), 'ownCase');
    expect(await aziz.fail('POST', desk(own, 'notes'), text('Я')), 'ownCase');
    expect(await queue(aziz, 'new'), isEmpty);
    // Фото из заметки о себе он тоже не откроет.
    await bahrom.ok('POST', desk(own, 'take'));
    final photo = await upload(bahrom);
    await bahrom.ok('POST', desk(own, 'notes'), {'key': 'p', 'photo': photo});
    expect(await open(aziz, '/support/files/$photo/l'), 404);
    for (final to in [azizId, master]) {
      expect(
        await bahrom.fail('POST', desk(own, 'transfer'), {'to': to}),
        'ownCase',
      );
    }
  });

  test('заблокированный пишет в поддержку, остальное закрыто', () async {
    await addBlock(db, clientId, from: now);
    final photo = await upload(client);
    final id = await create(client, topic: 'account', photos: [photo]);
    await client.ok('POST', mine(id, 'messages'), text('Почему?'));
    await client.ok('GET', mine(id, 'messages'));
    expect(await open(client, '/support/files/$photo/l'), 200);
    expect(await client.fail('GET', '/chats'), 'blocked');
    final (status, _) = await client.send('POST', '/files?kind=photo');
    expect(status, 403);
  });

  test('пределы на обращения и сообщения', () async {
    for (var i = 0; i < 5; i++) {
      await create(client);
    }
    Map<String, Object?> more() => {
      ...text('Ещё'),
      'side': 'client',
      'topic': 'other',
    };
    final (_, refused) = await client.send('POST', '/support/tickets', more());
    expect(refused, {'error': 'tooManyOpenTickets', 'max': 5});

    final all = (await client.ok('GET', '/support/tickets'))['items'] as List;
    for (final ticket in all) {
      await client.ok('POST', mine(ticket['id'] as int, 'close'));
    }
    for (var i = 0; i < 5; i++) {
      await create(client);
    }
    for (final ticket in all) {
      await client.ok('POST', mine(ticket['id'] as int, 'close'));
    }
    await db.execute(
      "UPDATE support_tickets SET state = 'closed', waiting_id = NULL, "
      "closed_at = now(), closed_by = 'user'",
    );
    expect(
      await client.fail('POST', '/support/tickets', more()),
      'tooManyTickets',
    );
    final id = all.first['id'] as int;
    for (var i = 10; i < 20; i++) {
      await client.ok('POST', mine(id, 'messages'), text('$i'));
    }
    // Двадцать за минуту: десять обращений и десять сообщений.
    expect(
      await client.fail('POST', mine(id, 'messages'), text('21')),
      'tooManyMessages',
    );
    now = now.add(const Duration(minutes: 2));
    await client.ok('POST', mine(id, 'messages'), text('21'));
  });

  test('страницы сообщений и очереди', () async {
    await db.execute(
      'UPDATE settings SET value = 1000 '
      "WHERE key LIKE 'support_%'",
    );
    addTearDown(
      () => db.execute(
        "UPDATE settings SET value = CASE key WHEN 'support_open_max' THEN 5 "
        "WHEN 'support_tickets_per_day' THEN 10 ELSE 20 END "
        "WHERE key LIKE 'support_%'",
      ),
    );
    final ids = [for (var i = 0; i < 22; i++) await create(client)];
    for (final (who, path) in [
      (client, '/support/tickets'),
      (aziz, '/staff/support/tickets?list=new'),
    ]) {
      final first = await who.ok('GET', path);
      final mark = path.contains('?') ? '&' : '?';
      final second = await who.ok('GET', '$path${mark}before=${first['next']}');
      final found = [
        for (final item in [...first['items'], ...second['items']]) item['id'],
      ];
      expect(found, who == client ? ids.reversed : ids);
      expect(second['next'], isNull);
    }

    final id = ids.first;
    for (var i = 0; i < 25; i++) {
      await client.ok('POST', mine(id, 'messages'), text('$i'));
    }
    final last = await client.ok('GET', mine(id, 'messages'));
    expect(
      [last['items'].first['text'], last['items'].last['text']],
      ['5', '24'],
    );
    final older = await client.ok(
      'GET',
      mine(id, 'messages?before=${last['next']}'),
    );
    expect(older['items'], hasLength(6));
    final after = last['items'][17]['id'];
    final fresh = await client.ok('GET', mine(id, 'messages?after=$after'));
    expect([for (final item in fresh['items']) item['text']], ['23', '24']);
  });

  test('непонятный запрос это отказ', () async {
    final id = await create(client);
    for (final body in <Map<String, Object?>>[
      {'text': 'без ключа'},
      {'key': 'a', 'text': ' '},
      {'key': 'a', 'text': 'x' * 4001},
      {'key': 'a', 'text': 'и', 'photo': 'f' * 32},
    ]) {
      expect(
        await client.fail('POST', mine(id, 'messages'), body),
        'badRequest',
      );
    }
    expect(
      await client.fail('POST', mine(id, 'messages'), {
        'key': 'a',
        'photo': 'нет такого',
      }),
      'notFound',
    );
    expect(
      await aziz.fail('GET', '/staff/support/tickets?list=x'),
      'badRequest',
    );
    expect(await aziz.fail('GET', desk(999999)), 'notFound');
  });
}
