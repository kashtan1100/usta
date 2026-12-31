import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

void main() {
  late Pool<void> db;
  late DateTime now;
  late TestClient client, other, master;
  late int clientId, masterId, workId;

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = DateTime.utc(2027, 1, 4, 5);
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
    final me = await master.ok('POST', '/me/works', {
      'title': 'Душевая',
      'category': 'Ванные',
      'image': 'shower',
      'termHours': 120,
      'price': 9000000,
    });
    workId = me['master']['works'][0]['id'] as int;
  });

  var keys = 0;
  String toMaster([String end = 'messages']) => '/chats/master/$masterId/$end';
  String toClient([String end = 'messages']) => '/chats/client/$clientId/$end';
  Map<String, Object?> text(String text, {String? key}) => {
    'key': key ?? 'key${keys++}',
    'text': text,
  };
  List<Object?> texts(Map<String, dynamic> page) => [
    for (final item in page['items'] as List) item['text'],
  ];
  Future<int> count() async =>
      (await db.row('SELECT count(*)::int AS n FROM messages'))!['n'] as int;

  test('переписка в обе стороны, непрочитанные и «прочитано»', () async {
    final empty = await client.ok('GET', toMaster());
    expect(empty, {'chat': null, 'items': isEmpty, 'next': null});
    expect((await client.ok('GET', '/chats'))['items'], isEmpty);

    await client.ok('POST', toMaster(), {
      ...text('  Привет '),
      'workId': workId,
    });
    final sent = await client.ok('POST', toMaster(), {
      'key': 'photo',
      'photo': 'before',
    });
    expect(sent['message'], containsPair('photo', 'before'));
    expect(sent['message'], containsPair('mine', true));

    final list = await master.ok('GET', '/chats');
    final chat = (list['items'] as List).single as Map<String, dynamic>;
    expect(
      (chat['side'], chat['unread'], chat['clientId']),
      ('master', 2, clientId),
    );
    expect(chat['work']['title'], 'Душевая');
    expect(chat['last']['photo'], 'before');
    expect(list['unread'], {'client': 0, 'master': 2});

    final page = await master.ok('GET', toClient());
    expect(texts(page), ['Привет', '']);
    expect(page['items'][0], containsPair('mine', false));
    expect(page['items'][0], containsPair('key', null));
    // Просто посмотрели: прочитанным не стало.
    expect(page['chat']['unread'], 2);

    final first = page['items'][0]['id'] as int;
    await master.ok('POST', toClient('read'), {'upTo': first});
    expect((await master.ok('GET', '/chats'))['unread']['master'], 1);
    await master.ok('POST', toClient('read'), {'upTo': first + 1000});
    await master.ok('POST', toClient('read'), {'upTo': first});
    expect((await master.ok('GET', '/chats'))['unread']['master'], 0);

    // Номер больше последнего не отметил прочитанным будущее.
    await client.ok('POST', toMaster(), text('Ещё'));
    expect((await master.ok('GET', '/chats'))['unread']['master'], 1);

    await master.ok('POST', toClient(), text('Здравствуйте'));
    final answered = await client.ok('GET', '/chats');
    expect(answered['unread'], {'client': 1, 'master': 0});
    expect((answered['items'] as List).single['masterName'], 'Шерзод Каримов');
    // О работе помним, даже если в новом сообщении её нет.
    expect((answered['items'] as List).single['work'], isNotNull);
  });

  test('повтор отправки не создаёт второе сообщение', () async {
    final body = text('Привет', key: 'один');
    final first = await client.ok('POST', toMaster(), body);
    final again = await client.ok('POST', toMaster(), body);
    expect(again['message'], first['message']);
    final both = await Future.wait([
      for (var i = 0; i < 5; i++)
        client.ok('POST', toMaster(), text('Сразу', key: 'два')),
    ]);
    expect({for (final sent in both) sent['message']['id']}, hasLength(1));
    expect(await count(), 2);

    // Тот же номер у другого человека это другое сообщение.
    await master.ok('POST', toClient(), text('Ответ', key: 'один'));
    expect(await count(), 3);
  });

  test('повтор первого сообщения и одновременное начало', () async {
    await db.rows(
      'INSERT INTO bookings (client_id, master_id, task, address, starts_at, '
      'ends_at, respond_by, arrival_code) VALUES (@client, @master, '
      "'Кран', 'Адрес', now(), now() + interval '3 hours', now(), '1234')",
      {'client': clientId, 'master': masterId},
    );
    await Future.wait([
      client.ok('POST', toMaster(), text('Привет', key: 'a')),
      client.ok('POST', toMaster(), text('Привет', key: 'a')),
      master.ok('POST', toClient(), text('Здравствуйте', key: 'a')),
    ]);
    expect(await count(), 2);
    expect((await client.ok('GET', '/chats'))['items'], hasLength(1));
  });

  test('чужую переписку не видно', () async {
    await client.ok('POST', toMaster(), text('Тайна'));

    // У другого клиента с этим мастером своя переписка, пустая.
    expect((await other.ok('GET', toMaster()))['items'], isEmpty);
    expect((await other.ok('GET', '/chats'))['items'], isEmpty);
    for (final app in [other, client]) {
      expect(await app.fail('GET', toClient()), anyOf('notFound', 'ownChat'));
      expect(
        await app.fail('POST', toClient(), text('Привет')),
        anyOf('notFound', 'ownChat'),
      );
      expect(await app.fail('POST', toClient('read'), {'upTo': 1}), 'notFound');
    }
    expect(await other.fail('POST', toMaster('read'), {'upTo': 1}), 'notFound');

    final guest = TestClient(client.handler);
    for (final path in ['/chats', toMaster(), toClient()]) {
      expect(await guest.fail('GET', path), 'unauthorized');
    }
    expect(await guest.fail('POST', toMaster(), text('Я')), 'unauthorized');
    expect(await count(), 1);
  });

  test('мастер пишет только тем, кто писал или записался', () async {
    expect(await master.fail('GET', toClient()), 'notFound');
    expect(await master.fail('POST', toClient(), text('Реклама')), 'notFound');

    await addBooking(db, client: clientId, master: masterId);
    expect((await master.ok('GET', toClient()))['items'], isEmpty);
    final sent = await master.ok('POST', toClient(), text('Уточню про кран'));
    // Адрес и телефон сами в переписку не попадают.
    expect('$sent', isNot(contains('Адрес')));
    final chats = '${await master.ok('GET', '/chats')}';
    expect(chats, isNot(contains('Адрес')));
    expect(chats, isNot(contains('901234561')));
    expect('${await client.ok('GET', '/chats')}', isNot(contains('901234563')));
    expect(texts(await client.ok('GET', toMaster())), ['Уточню про кран']);

    // Клиент это не мастер, и себе не пишут.
    expect(
      await master.fail('POST', '/chats/master/$clientId/messages', text('Я')),
      'notFound',
    );
    expect(await master.fail('POST', toMaster(), text('Я')), 'ownChat');
  });

  test('страницы и только новые', () async {
    for (var i = 1; i <= 45; i++) {
      now = now.add(const Duration(seconds: 10));
      await client.ok('POST', toMaster(), text('$i'));
    }
    final last = await master.ok('GET', toClient());
    expect(texts(last), [for (var i = 26; i <= 45; i++) '$i']);
    final middle = await master.ok(
      'GET',
      '${toClient()}?before=${last['next']}',
    );
    expect(texts(middle), [for (var i = 6; i <= 25; i++) '$i']);
    final first = await master.ok(
      'GET',
      '${toClient()}?before=${middle['next']}',
    );
    expect(texts(first), [for (var i = 1; i <= 5; i++) '$i']);
    expect(first['next'], isNull);

    final newest = last['items'].last['id'];
    final nothing = await master.ok('GET', '${toClient()}?after=$newest');
    expect(
      nothing,
      allOf(containsPair('items', isEmpty), containsPair('next', null)),
    );
    // Долго не было: новых больше страницы.
    final from = first['items'].last['id'];
    final after = await master.ok('GET', '${toClient()}?after=$from');
    expect(texts(after), [for (var i = 6; i <= 25; i++) '$i']);
    expect(after['next'], after['items'].last['id']);
    expect(await master.fail('GET', '${toClient()}?after=x'), 'badRequest');
  });

  test('что нельзя отправить', () async {
    for (final body in <Map<String, Object?>>[
      {'text': 'без номера'},
      {'key': 'a'},
      text('   '),
      text('а' * 4001),
      text('ноль\u0000'),
      {'key': 'a' * 65, 'text': 'Привет'},
      {'key': 'a', 'photo': 'https://example.com/a.png'},
      {'key': 'a', 'text': 'Подпись', 'photo': 'before'},
      {...text('Привет'), 'workId': workId + 1000},
    ]) {
      expect(await client.fail('POST', toMaster(), body), 'badRequest');
    }
    expect(
      await client.fail('POST', '/chats/master/999999/messages', text('Кто?')),
      'notFound',
    );
    expect(await count(), 0);
    // Неудачная попытка переписку не начинает.
    expect((await master.ok('GET', '/chats'))['items'], isEmpty);
  });

  test('слишком часто', () async {
    for (var i = 0; i < 30; i++) {
      await client.ok('POST', toMaster(), text('$i', key: 'много$i'));
    }
    expect(
      await client.fail('POST', toMaster(), text('31')),
      'tooManyMessages',
    );
    // Повтор уже отправленного проходит, другие люди не страдают.
    await client.ok('POST', toMaster(), text('0', key: 'много0'));
    await master.ok('POST', toClient(), text('Не торопитесь'));
    now = now.add(const Duration(seconds: 61));
    await client.ok('POST', toMaster(), text('31'));

    await db.execute(
      "UPDATE settings SET value = 1 WHERE key = 'new_chats_per_day'",
    );
    addTearDown(
      () => db.execute(
        "UPDATE settings SET value = 30 WHERE key = 'new_chats_per_day'",
      ),
    );
    final second = await addMaster(db);
    final path = '/chats/master/$second/messages';
    expect(await client.fail('POST', path, text('Привет')), 'tooManyChats');
    now = now.add(const Duration(days: 1));
    await client.ok('POST', path, text('Привет'));
    // Свежая переписка первая.
    final list = (await client.ok('GET', '/chats'))['items'] as List;
    expect([for (final chat in list) chat['masterId']], [second, masterId]);
    final short = await client.ok('GET', '/chats?limit=1');
    expect(short['items'], hasLength(1));
    expect(short['more'], {'client': true, 'master': false});
  });

  test('один человек и клиент, и мастер', () async {
    final second = await addMaster(db);
    await client.ok('POST', toMaster(), text('Вы свободны?'));
    await master.ok('POST', '/chats/master/$second/messages', text('Коллега'));
    final items = (await master.ok('GET', '/chats'))['items'] as List;
    expect(
      {for (final chat in items) chat['side']: chat['last']['text']},
      {'master': 'Вы свободны?', 'client': 'Коллега'},
    );
  });
}
