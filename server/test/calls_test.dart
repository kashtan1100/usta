import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart';
import 'package:test/test.dart';
import 'package:usta_server/calls.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/server.dart';
import 'package:usta_server/staff.dart';

import 'helpers.dart';

/// Одно открытое приложение: настоящее соединение с сервером.
class Phone {
  Phone._(this.client, this.device, this.socket);

  final TestClient client;
  final String device;
  final WebSocket socket;
  final events = <Map<String, dynamic>>[];
  final _changed = StreamController<void>.broadcast();

  static Future<Phone> open(int port, TestClient client, String device) async {
    final socket = await WebSocket.connect('ws://127.0.0.1:$port/calls/socket');
    final phone = Phone._(client, device, socket);
    socket.listen((data) {
      phone.events.add(jsonDecode(data as String) as Map<String, dynamic>);
      phone._changed.add(null);
    });
    phone.send({'token': client.token, 'device': device});
    await phone.wait((event) => event['type'] == 'ready');
    return phone;
  }

  void send(Map<String, Object?> message) => socket.add(jsonEncode(message));

  Future<Map<String, dynamic>> wait(
    bool Function(Map<String, dynamic>) test,
  ) async {
    while (true) {
      final found = events.where(test).firstOrNull;
      if (found != null) return found;
      await _changed.stream.first.timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw StateError('$device не дождался: $events'),
      );
    }
  }

  Future<Map<String, dynamic>> state(String state) async =>
      (await wait(
            (event) =>
                event['type'] == 'call' && event['call']['state'] == state,
          ))['call']
          as Map<String, dynamic>;

  Future<Map<String, dynamic>> call(String peer, int id) =>
      client.ok('POST', '/calls', {'peer': peer, 'id': id, 'device': device});

  Future<Map<String, dynamic>> accept(Object? id) =>
      client.ok('POST', '/calls/$id/accept', {'device': device});

  Future<void> end(Object? id) => client.ok('POST', '/calls/$id/end');
}

void main() {
  late Pool<void> db;
  late HttpServer server;
  late TestClient client, other, master;
  late int clientId, masterId;
  final phones = <Phone>[];
  final config = Config.load(
    overrides: {
      'DEV': 'true',
      'STUN_URLS': 'stun:a.test',
      'TURN_URLS': 'turn:a.test, turns:b.test',
      'TURN_SECRET': 'secret',
    },
  );

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    final handler = createHandler(db, config);
    server = await serve(handler, InternetAddress.loopbackIPv4, 0);
    client = TestClient(handler);
    other = TestClient(handler);
    master = TestClient(handler);
    clientId = (await client.signIn('901234561'))['id'] as int;
    await other.signIn('901234562');
    masterId = (await master.signIn('901234563', role: 'master'))['id'] as int;
    for (final app in [master, other]) {
      await app.ok('PUT', '/me/master', {
        'fullName': 'Шерзод Каримов',
        'trades': ['plumber'],
        'experience': 'over9',
        'districts': 'Чиланзар',
        'priceFrom': 150000,
      });
    }
  });
  tearDown(() async {
    for (final phone in phones) {
      await phone.socket.close(1001);
    }
    phones.clear();
    // Сервер дописывает закончившиеся звонки, базу пока чистить рано.
    for (var i = 0; i < 200; i++) {
      final active = await db.rows(
        "SELECT 1 AS yes FROM calls WHERE status = 'active'",
      );
      if (active.isEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await server.close(force: true);
  });

  Future<Phone> open(TestClient client, [String device = 'one']) async {
    final phone = await Phone.open(server.port, client, device);
    phones.add(phone);
    return phone;
  }

  /// Чем кончился последний звонок: пишется чуть позже самого события.
  Future<Row> last() async {
    for (var i = 0; i < 100; i++) {
      final row = await db.row(
        'SELECT c.*, m.silent, m.sender_id FROM calls c '
        'JOIN messages m ON m.call_id = c.id ORDER BY c.id DESC LIMIT 1',
      );
      if (row != null) return row;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    throw StateError('Звонок не записан');
  }

  Future<void> limit(String key, int value) => db.rows(
    'UPDATE settings SET value = @value WHERE key = @key',
    {'key': key, 'value': value},
  );

  Future<int> talk(Phone from, Phone to, Map<String, dynamic> call) async {
    await to.state('ringing');
    await to.accept(call['id']);
    await from.state('connecting');
    for (final phone in [from, to]) {
      phone.send({'type': 'connected', 'callId': call['id']});
    }
    await from.state('talking');
    await to.state('talking');
    return call['id'] as int;
  }

  test('разговор: вызов, ответ, обмен, конец и строка в переписке', () async {
    final caller = await open(client);
    final callee = await open(master);
    final call = await caller.call('master', masterId);
    expect(
      (call['state'], call['outgoing'], call['side'], call['peerName']),
      ('ringing', true, 'client', 'Шерзод Каримов'),
    );
    final incoming = await callee.state('ringing');
    expect(
      (incoming['outgoing'], incoming['side'], incoming['peerId']),
      (false, 'master', clientId),
    );

    // Пока не ответили, настройки связи второму не передаём.
    caller.send({
      'type': 'signal',
      'callId': call['id'],
      'data': {'x': 0},
    });
    await callee.accept(call['id']);
    await caller.state('connecting');
    caller.send({
      'type': 'signal',
      'callId': call['id'],
      'data': {'x': 1},
    });
    final signal = await callee.wait((event) => event['type'] == 'signal');
    expect(signal['data'], {'x': 1});

    // Звук пошёл только у одного: разговор ещё не начался.
    caller.send({'type': 'connected', 'callId': call['id']});
    caller.send({'type': 'connected', 'callId': call['id']});
    callee.send({'type': 'connected', 'callId': call['id']});
    await caller.state('talking');
    await callee.end(call['id']);
    expect((await caller.state('ended'))['status'], 'done');
    final row = await last();
    expect((row['status'], row['silent']), ('done', true));

    final page = await master.ok('GET', '/chats/client/$clientId/messages');
    final message = (page['items'] as List).single;
    expect(message['call'], {'status': 'done', 'seconds': isA<int>()});
    expect((message['mine'], message['text']), (false, ''));
    expect(page['chat']['unread'], 0);
  });

  test('не ответил: пропущенный и непрочитанный', () async {
    await limit('call_ring_seconds', 1);
    addTearDown(() => limit('call_ring_seconds', 45));
    final caller = await open(client);
    final callee = await open(master);
    await caller.call('master', masterId);
    expect((await caller.state('ended'))['status'], 'missed');
    expect((await callee.state('ended'))['status'], 'missed');
    expect((await last())['status'], 'missed');
    expect((await master.ok('GET', '/chats'))['unread']['master'], 1);
    expect((await client.ok('GET', '/chats'))['unread']['client'], 0);
  });

  test('отклонил и отменил', () async {
    final caller = await open(client);
    final callee = await open(master);
    final first = await caller.call('master', masterId);
    await callee.end(first['id']);
    expect((await caller.state('ended'))['status'], 'declined');
    // Повтор не ошибка, ответить уже нельзя.
    await callee.end(first['id']);
    expect(
      await master.fail('POST', '/calls/${first['id']}/accept', {
        'device': 'one',
      }),
      'callEnded',
    );

    caller.events.clear();
    callee.events.clear();
    final second = await caller.call('master', masterId);
    await caller.end(second['id']);
    expect((await callee.state('ended'))['status'], 'cancelled');
  });

  test('занято, приложение закрыто', () async {
    final caller = await open(client);
    final offline = await caller.call('master', masterId);
    expect((offline['state'], offline['status']), ('ended', 'offline'));

    final callee = await open(master);
    final third = await open(other);
    await talk(caller, callee, await caller.call('master', masterId));
    final busy = await third.call('master', masterId);
    expect(busy['status'], 'busy');
    expect(
      await client.fail('POST', '/calls', {
        'peer': 'master',
        'id': masterId,
        'device': 'one',
      }),
      'callExists',
    );
    // Чужой звонок не закончить и не принять.
    await third.end(offline['id']);
    expect((await master.ok('GET', '/chats'))['unread']['master'], 2);
  });

  test('позвонили друг другу одновременно: один разговор', () async {
    final a = await open(client);
    final b = await open(master);
    final first = await a.call('master', masterId);
    final second = await b.call('client', clientId);
    expect((second['id'], second['state']), (first['id'], 'connecting'));
    await a.state('connecting');
  });

  test('мастер звонит только тому, кто ему писал или звонил', () async {
    final callee = await open(client);
    final caller = await open(master);
    final body = {'peer': 'client', 'id': clientId, 'device': 'one'};
    expect(await master.fail('POST', '/calls', body), 'notFound');
    await callee.call('master', masterId).then((c) => callee.end(c['id']));
    await last();
    // Переписка уже есть.
    final call = await caller.call('client', clientId);
    expect(call['state'], 'ringing');
  });

  test('себе не звонят, без входа и без соединения тоже', () async {
    final body = {'peer': 'master', 'id': masterId, 'device': 'one'};
    expect(await master.fail('POST', '/calls', body), 'ownChat');
    expect(await client.fail('POST', '/calls', body), 'callNotReady');
    client.token = null;
    expect(await client.fail('POST', '/calls', body), 'unauthorized');
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/calls/socket',
    );
    socket.add(jsonEncode({'token': 'чужой', 'device': 'x'}));
    await socket.drain<void>();
    expect(socket.closeCode, 4401);
    await expectLater(
      WebSocket.connect(
        'ws://127.0.0.1:${server.port}/calls/socket',
        headers: {'origin': 'https://evil.test'},
      ),
      throwsA(isA<WebSocketException>()),
    );
  });

  test('два окна: звонят оба, отвечает первое, второе замолкает', () async {
    final caller = await open(client);
    final first = await open(master, 'first');
    final second = await open(master, 'second');
    final call = await caller.call('master', masterId);
    await second.state('ringing');
    await talk(caller, first, call);
    expect((await second.state('ended'))['status'], 'elsewhere');
    expect(
      await master.fail('POST', '/calls/${call['id']}/accept', {
        'device': 'second',
      }),
      'callEnded',
    );
    // Закрыли лишнее окно: разговор идёт.
    await second.socket.close(1001);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(caller.events.last['call']['state'], 'talking');
  });

  test('окно закрыли: звонок заканчивается сразу', () async {
    final caller = await open(client);
    final callee = await open(master);
    await talk(caller, callee, await caller.call('master', masterId));
    await callee.socket.close(1001);
    final ended = await caller.state('ended');
    expect((ended['status'], ended['lost']), ('done', true));

    // Браузер не попрощался, но приложение успело предупредить.
    final third = await open(master, 'three');
    final second = await caller.call('master', masterId);
    await third.state('ringing');
    caller.events.clear();
    await third.accept(second['id']);
    await caller.state('connecting');
    third.send({'type': 'leave'});
    expect((await caller.state('ended'))['status'], 'failed');

    final again = await open(master, 'two');
    await caller.call('master', masterId);
    await again.state('ringing');
    await caller.socket.close(1001);
    expect((await again.state('ended'))['status'], 'cancelled');
  });

  test('связь пропала: ждём, вернулась вовремя, разговор идёт', () async {
    await limit('call_lost_seconds', 1);
    addTearDown(() => limit('call_lost_seconds', 10));
    final caller = await open(client);
    final callee = await open(master);
    final id = await talk(
      caller,
      callee,
      await caller.call('master', masterId),
    );
    await callee.socket.close(3000);
    final back = await open(master);
    final ready = back.events.first['call'] as Map<String, dynamic>;
    expect((ready['id'], ready['state']), (id, 'talking'));
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(caller.events.last['call']['state'], 'talking');

    await back.socket.close(3000);
    expect((await caller.state('ended'))['lost'], true);
  });

  test('ответил, но не соединились', () async {
    await limit('call_connect_seconds', 1);
    addTearDown(() => limit('call_connect_seconds', 20));
    final caller = await open(client);
    final callee = await open(master);
    final call = await caller.call('master', masterId);
    await callee.accept(call['id']);
    expect((await caller.state('ended'))['status'], 'failed');
  });

  test('частые звонки', () async {
    final caller = await open(client);
    final body = {'peer': 'master', 'id': masterId, 'device': 'one'};
    for (var i = 0; i < 5; i++) {
      await caller.call('master', masterId);
    }
    expect(await client.fail('POST', '/calls', body), 'tooManyCalls');
    // Отказ не оставил человека занятым.
    await db.rows("UPDATE calls SET created_at = now() - interval '2 hours'");
    expect((await caller.call('master', masterId))['status'], 'offline');
  });

  test('сервер выключили во время звонка', () async {
    await db.rows(
      'INSERT INTO calls (client_id, master_id, caller_id) '
      'VALUES (@client, @master, @client)',
      {'client': clientId, 'master': masterId},
    );
    await Calls(db, config).closeForgotten();
    final row = await last();
    expect(
      (row['status'], row['silent'], row['sender_id']),
      ('missed', false, clientId),
    );
  });

  test('помощники связи: секрет не уходит, пароль временный', () {
    final servers = iceServers(config, DateTime.utc(2027));
    expect(servers.first, {
      'urls': ['stun:a.test'],
    });
    expect(servers.last['urls'], ['turn:a.test', 'turns:b.test']);
    expect(servers.last['username'], '1798783200:usta');
    expect('$servers', isNot(contains('secret')));
    // Без настроек пусто: рядом стоящие приложения соединятся и так.
    final empty = Config.load(
      overrides: {'STUN_URLS': '', 'TURN_URLS': '', 'TURN_SECRET': ''},
    );
    expect(iceServers(empty, DateTime.utc(2027)), isEmpty);
  });

  test('заблокировали посреди разговора: он кончается', () async {
    final admin = TestClient(client.handler);
    final adminId = (await admin.signIn('901234569'))['id'] as int;
    await addStaff(db, adminId, StaffRole.admin);
    final a = await Phone.open(server.port, client, 'a');
    final b = await Phone.open(server.port, master, 'b');
    phones.addAll([a, b]);
    final call = await a.call('master', masterId);
    await b.accept(call['id']);
    await admin.ok('POST', '/staff/users/$masterId/block', {
      'days': 3,
      'reason': 'Грубость',
    });
    await a.state('ended');
    await b.socket.done.timeout(const Duration(seconds: 5));
    expect(b.socket.closeCode, 4401);
  });
}
