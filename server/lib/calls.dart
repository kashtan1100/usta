import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'blocks.dart';
import 'chats.dart';
import 'config.dart';
import 'db.dart';
import 'http.dart';
import 'schedule.dart';
import 'visits.dart';

/// Звонки голосом. Сам голос идёт между приложениями, сервер его не слышит:
/// он решает, кто кому может звонить, зовёт второго и передаёт настройки связи.
///
/// Каждое открытое приложение держит соединение `/calls/socket`, по нему
/// приходят события. Начать, ответить и закончить: обычные запросы.
void addCallRoutes(Router router, Pool<void> db, Calls calls) {
  router.get('/calls/socket', calls._socket);

  /// `peer` и `id` называют собеседника, как в адресах переписки.
  router.post('/calls', (Request request) async {
    final user = await requireUser(request, db);
    final body = await readJson(request);
    final pair = ChatPair(
      user,
      body.oneOf('peer', sides),
      '${body.integer('id', min: 1, max: 9007199254740991)}',
    );
    return json(await calls.start(pair, body.text('device', max: 64)));
  });

  router.post('/calls/<id|[0-9]+>/accept', (Request request, String id) async {
    final user = await requireUser(request, db);
    final device = (await readJson(request)).text('device', max: 64);
    return json(calls.accept(user, int.tryParse(id), device));
  });

  /// Отклонить, отменить и закончить разговор: что именно, видно по звонку.
  router.post('/calls/<id|[0-9]+>/end', (Request request, String id) async {
    final user = await requireUser(request, db);
    final body = await readJson(request, optional: true);
    await calls.end(user, int.tryParse(id), isLost: body['lost'] == true);
    return json({'ok': true});
  });
}

/// Звонят, соединяются, говорят, закончили.
enum _State { ringing, connecting, talking, ended }

/// Одно открытое приложение.
class _Device {
  _Device(this.user, this.id, this.channel);

  final int user;
  final String id;
  final WebSocketChannel channel;

  /// Приложение предупредило, что закрывается.
  bool isLeaving = false;

  /// Сервер уже закрывает соединение: второе закрытие стёрло бы код причины.
  bool isDropped = false;

  void send(Row message) => channel.sink.add(jsonEncode(message));
}

/// Идущий звонок.
class _Call {
  _Call(this.pair, this.device, this.names);

  /// Глазами звонящего.
  final ChatPair pair;

  /// Как зовут клиента и мастера и их аватары.
  final Row names;

  late final int id;
  _State state = _State.ringing;

  /// С какого устройства говорит каждый. Второй, пока не ответил, null.
  final String device;
  String? otherDevice;

  /// У кого уже пошёл звук.
  final heard = <int>{};
  DateTime? connectedAt;
  Timer? timer;

  /// Кого ждём после обрыва связи.
  final lost = <int, Timer>{};
  int signals = 0;

  /// Кто звонит, кому и кто из них второй.
  int get caller => pair.user;
  int get callee => pair.other;
  int other(int user) => user == caller ? callee : caller;

  /// С какого устройства этот человек говорит. null: ещё не ответил.
  String? deviceOf(int user) => user == caller ? device : otherDevice;
}

/// Все идущие звонки. Живут в памяти: сервер один, а после его выключения
/// говорить всё равно не о чем.
class Calls {
  Calls(this._db, this._config, {this._clock = DateTime.now});

  final Pool<void> _db;
  final Config _config;
  final Clock _clock;

  final _devices = <int, Map<String, _Device>>{};

  /// Кто сейчас звонит, говорит или слышит вызов. Звонок у человека один.
  final _busy = <int, _Call>{};

  /// Сервер выключили во время звонка: считаем, что связь пропала.
  Future<void> closeForgotten() => _db.runTx((tx) async {
    final now = _clock();
    final rows = await tx.rows(
      "UPDATE calls SET ended_at = @now::timestamptz, status = CASE "
      "WHEN connected_at IS NULL THEN 'missed' ELSE 'done' END "
      "WHERE status = 'active' RETURNING *",
      {'now': now},
    );
    for (final row in rows) {
      final isClient = row['caller_id'] == row['client_id'];
      await addCallMessage(
        tx,
        ChatPair(
          row['caller_id'] as int,
          isClient ? 'master' : 'client',
          '${row[isClient ? 'master_id' : 'client_id']}',
        ),
        row['id'] as int,
        now,
        silent: row['status'] == 'done',
      );
    }
  });

  // Соединение

  late final Handler _upgrade = webSocketHandler(
    (WebSocketChannel channel, String? _) => unawaited(_listen(channel)),
    pingInterval: const Duration(seconds: 5),
  );

  /// Открывает соединение WebSocket.
  FutureOr<Response> _socket(Request request) {
    // На WebSocket правила браузера о чужих сайтах не действуют.
    if (isForeign(request)) throw const ApiError(403, 'badRequest');
    return _upgrade(request);
  }

  /// Слушает одно устройство, пока оно не отключится.
  Future<void> _listen(WebSocketChannel channel) async {
    _Device? device;
    // Не представился: держать соединение незачем.
    final silence = Timer(const Duration(seconds: 10), channel.sink.close);
    try {
      await for (final data in channel.stream) {
        if (data is! String || data.length > 64 * 1024) break;
        final message = jsonDecode(data) as Map<String, dynamic>;
        if (device == null) {
          // Ключ первым сообщением: адреса попадают в журналы.
          final user = await userByToken(message.text('token'), _db, _clock());
          // 4401: приложение не будет подключаться снова и снова.
          if (user == null || user.block != null) {
            await channel.sink.close(
              4401,
              user == null ? 'unauthorized' : 'blocked',
            );
            return;
          }
          silence.cancel();
          device = _Device(user.id, message.text('device', max: 64), channel);
          _join(device);
        } else if (message['type'] == 'leave') {
          device.isLeaving = true;
          break;
        } else {
          await _receive(device, message);
        }
      }
    } on Object catch (error) {
      // Непонятное сообщение: соединение закрываем, звонок решит `_leave`.
      if (error is! ApiError && error is! FormatException) {
        stderr.writeln('Соединение звонков: $error');
      }
    } finally {
      silence.cancel();
      if (!(device?.isDropped ?? false)) unawaited(channel.sink.close());
      // 1001: окно закрыли или страницу обновили, ждать некого. Браузер
      // говорит это не всегда, поэтому приложение предупреждает и само.
      if (device != null) {
        _leave(device, isClosed: device.isLeaving || channel.closeCode == 1001);
      }
    }
  }

  /// Устройство подключилось или вернулось после обрыва.
  void _join(_Device device) {
    final previous = (_devices[device.user] ??= {})[device.id];
    _devices[device.user]![device.id] = device;
    unawaited(previous?.channel.sink.close());
    final call = _busy[device.user];
    final own = call?.deviceOf(device.user);
    if (own == device.id) call!.lost.remove(device.user)?.cancel();
    device.send({
      'type': 'ready',
      // Приложение открыли, пока ему звонят, или связь вернулась.
      'call': call == null || own != null && own != device.id
          ? null
          : _view(call, device.user),
    });
  }

  /// Устройство отключилось.
  void _leave(_Device device, {required bool isClosed}) {
    final devices = _devices[device.user];
    // Уже подключилось заново.
    if (devices?[device.id] != device) return;
    devices!.remove(device.id);
    if (devices.isEmpty) _devices.remove(device.user);
    final call = _busy[device.user];
    if (call == null || call.deviceOf(device.user) != device.id) return;
    void finish() => unawaited(_hangUp(call, device.user, isLost: true));
    if (isClosed) return finish();
    call.lost[device.user]?.cancel();
    call.lost[device.user] = Timer(_wait('call_lost_seconds'), finish);
  }

  /// Сообщение от устройства о его звонке.
  Future<void> _receive(_Device device, Map<String, dynamic> message) async {
    final call = _busy[device.user];
    // Опоздало: звонок уже закончился или идёт в другом окне.
    if (call == null ||
        call.id != message['callId'] ||
        call.deviceOf(device.user) != device.id ||
        call.state == _State.ringing) {
      return;
    }
    switch (message['type']) {
      case 'signal':
        final data = message['data'];
        if (data is! Map || ++call.signals > 1000) throw ApiError.badRequest;
        final other = call.other(device.user);
        _devices[other]?[call.deviceOf(other)]?.send({
          'type': 'signal',
          'callId': call.id,
          'data': data,
        });
      case 'connected':
        call.heard.add(device.user);
        if (call.state != _State.connecting || call.heard.length < 2) return;
        call
          ..timer?.cancel()
          ..state = _State.talking
          ..connectedAt = _clock();
        _tell(call);
        await _db.rows(
          'UPDATE calls SET connected_at = @at::timestamptz '
          "WHERE id = @id AND status = 'active'",
          {'id': call.id, 'at': call.connectedAt},
        );
    }
  }

  // Звонок

  Settings? _settings;

  /// Срок из `settings`, в секундах.
  Duration _wait(String key) => Duration(seconds: _settings![key]);

  /// Начинает звонок с этого устройства.
  Future<Row> start(ChatPair pair, String device) async {
    final now = _clock();
    // Позвонили друг другу одновременно: это один разговор.
    final incoming = _busy[pair.user];
    if (incoming != null &&
        incoming.caller == pair.other &&
        incoming.state == _State.ringing) {
      return accept(pair.user, incoming.id, device);
    }
    final chat = await _db.row(
      'SELECT 1 AS yes FROM chats WHERE ${ChatPair.where}',
      pair.values,
    );
    if (chat == null) await pair.check(_db);
    await checkReachable(_db, pair.other, now);
    final names = (await _db.row(
      'SELECT p.full_name AS master, u.name AS client, '
      'u.avatar AS "clientAvatar", '
      '(SELECT avatar FROM users WHERE id = p.id) AS "masterAvatar" '
      'FROM masters p, users u WHERE p.id = @master AND u.id = @client',
      pair.values,
    ))!;
    final settings = _settings = await Settings.load(_db);

    // Отсюда и до записи в `_busy` ждать нельзя: звонок у человека один.
    final own = _busy[pair.user];
    if (own != null) {
      // Вызов навстречу пришёл, пока мы спрашивали базу.
      if (own.caller == pair.other && own.state == _State.ringing) {
        return accept(pair.user, own.id, device);
      }
      throw const ApiError(409, 'callExists');
    }
    if (_devices[pair.user]?[device] == null) {
      // По какому соединению отвечать, неизвестно.
      throw const ApiError(409, 'callNotReady');
    }
    final call = _Call(pair, device, names);
    final refusal = _busy.containsKey(pair.other)
        ? 'busy'
        : _devices.containsKey(pair.other)
        ? null
        : 'offline';
    _busy[pair.user] = call;
    if (refusal == null) _busy[pair.other] = call;
    try {
      call.id = await _db.runTx(
        (tx) => _insert(tx, pair, settings, now, isNew: chat == null),
      );
    } catch (_) {
      _release(call);
      rethrow;
    }
    if (refusal != null) {
      await _finish(call, refusal);
      return _view(call, pair.user, status: refusal);
    }
    // Пока записывали, звонящий закрыл окно.
    if (_devices[pair.user]?[device] == null) {
      await _finish(call, 'cancelled');
      return _view(call, pair.user, status: 'cancelled');
    }
    call.timer = Timer(
      _wait('call_ring_seconds'),
      () => unawaited(_finish(call, 'missed')),
    );
    _tell(call);
    return _view(call, pair.user);
  }

  /// Записывает звонок в базу и возвращает его номер.
  Future<int> _insert(
    Session tx,
    ChatPair pair,
    Settings settings,
    DateTime now, {
    required bool isNew,
  }) async {
    final recent = (await tx.row(
      'SELECT count(*) FILTER (WHERE created_at > @minute::timestamptz)::int '
      'AS minute, count(*) FILTER (WHERE client_id = @client '
      "AND master_id = @master AND status NOT IN ('active', 'done') "
      'AND created_at > coalesce((SELECT max(created_at) FROM calls '
      'WHERE client_id = @client AND master_id = @master '
      "AND status = 'done'), '-infinity'))::int AS unanswered "
      'FROM calls WHERE caller_id = @user AND created_at > @hour::timestamptz',
      {
        ...pair.values,
        'user': pair.user,
        'minute': now.subtract(const Duration(minutes: 1)),
        'hour': now.subtract(const Duration(hours: 1)),
      },
    ))!;
    if (recent['minute'] as int >= settings['calls_per_minute'] ||
        recent['unanswered'] as int >= settings['calls_unanswered_max']) {
      throw const ApiError(429, 'tooManyCalls');
    }
    if (isNew) await checkNewChats(tx, pair.user, now);
    final row = await tx.row(
      'INSERT INTO calls (client_id, master_id, caller_id, created_at) '
      'VALUES (@client, @master, @user, @now::timestamptz) RETURNING id',
      {...pair.values, 'user': pair.user, 'now': now},
    );
    return row!['id'] as int;
  }

  /// Человек ответил на этом устройстве.
  Row accept(int user, int? id, String device) {
    final call = _find(user, id);
    // Повтор после обрыва связи.
    if (call.otherDevice == device) return _view(call, user);
    if (user != call.callee || call.state != _State.ringing) {
      throw const ApiError(409, 'callEnded');
    }
    if (_devices[user]?[device] == null) {
      throw const ApiError(409, 'callNotReady');
    }
    call
      ..timer?.cancel()
      ..otherDevice = device
      ..state = _State.connecting
      ..timer = Timer(
        _wait('call_connect_seconds'),
        () => unawaited(_finish(call, 'failed')),
      );
    _tell(call);
    return _view(call, user);
  }

  /// Человека заблокировали: разговор кончается, соединения закрываются.
  Future<void> drop(int user) async {
    final call = _busy[user];
    if (call != null) await _hangUp(call, user, isLost: false);
    final devices = [...?_devices.remove(user)?.values];
    for (final device in devices) {
      device.isDropped = true;
      unawaited(device.channel.sink.close(4401, 'blocked'));
    }
  }

  /// Повтор не ошибка: звонок мог закончиться сам.
  Future<void> end(int user, int? id, {bool isLost = false}) async {
    final call = _busy[user];
    if (call != null && call.id == id) {
      await _hangUp(call, user, isLost: isLost);
    }
  }

  /// Положили трубку или связь пропала: чем это считать, зависит от состояния.
  Future<void> _hangUp(_Call call, int user, {required bool isLost}) =>
      _finish(call, switch (call.state) {
        _State.talking => 'done',
        _State.connecting => 'failed',
        _ when user == call.caller => 'cancelled',
        _ => 'declined',
      }, isLost: isLost);

  /// Идущий звонок человека с этим номером.
  _Call _find(int user, int? id) {
    final call = _busy[user];
    return call != null && call.id == id
        ? call
        : throw const ApiError(409, 'callEnded');
  }

  /// Останавливает таймеры звонка и освобождает обоих.
  void _release(_Call call) {
    call.timer?.cancel();
    for (final timer in call.lost.values) {
      timer.cancel();
    }
    call
      ..lost.clear()
      ..state = _State.ended;
    for (final user in [call.caller, call.callee]) {
      if (_busy[user] == call) _busy.remove(user);
    }
  }

  /// Заканчивает звонок один раз, с каким итогом: [status].
  Future<void> _finish(_Call call, String status, {bool isLost = false}) async {
    if (call.state == _State.ended) return;
    final wasBusy = _busy[call.callee] == call;
    _release(call);
    final now = _clock();
    // Сначала люди, потом база: она могла отключиться.
    for (final user in [call.caller, if (wasBusy) call.callee]) {
      for (final device in [...?_devices[user]?.values]) {
        final own = call.deviceOf(user);
        if (own == null || own == device.id) {
          device.send({
            'type': 'call',
            'call': _view(call, user, status: status, isLost: isLost),
          });
        }
      }
    }
    try {
      await _db.runTx((tx) async {
        await tx.rows(
          'UPDATE calls SET status = @status, ended_at = @now::timestamptz, '
          'connected_at = coalesce(connected_at, @connected::timestamptz) '
          'WHERE id = @id',
          {
            'id': call.id,
            'status': status,
            'now': now,
            'connected': call.connectedAt,
          },
        );
        await addCallMessage(
          tx,
          call.pair,
          call.id,
          now,
          silent: const {'done', 'declined', 'failed'}.contains(status),
        );
      });
    } catch (error) {
      // Останется незаконченным, при запуске сервера закроет closeForgotten.
      stderr.writeln('Звонок ${call.id}: $error');
    }
  }

  /// Рассказывает обоим, что со звонком. Остальные окна ответившего замолкают.
  void _tell(_Call call) {
    for (final user in [call.caller, call.callee]) {
      final own = call.deviceOf(user);
      for (final device in [...?_devices[user]?.values]) {
        if (own == null || own == device.id) {
          device.send({'type': 'call', 'call': _view(call, user)});
        } else if (user == call.callee && call.state == _State.connecting) {
          device.send({
            'type': 'call',
            'call': _view(call, user, status: 'elsewhere'),
          });
        }
      }
    }
  }

  /// Звонок глазами [user]. [status]: чем кончился.
  Row _view(_Call call, int user, {String? status, bool isLost = false}) {
    final isOutgoing = user == call.caller;
    final toMe = (call.pair.side == 'client') != isOutgoing;
    return {
      'id': call.id,
      'state': status == null ? call.state.name : 'ended',
      'status': status,
      'lost': isLost,
      'outgoing': isOutgoing,
      'side': toMe ? 'master' : 'client',
      'peerId': call.other(user),
      'peerName': call.names[toMe ? 'client' : 'master'],
      'peerAvatar': call.names[toMe ? 'clientAvatar' : 'masterAvatar'],
      'ice': status == null ? iceServers(_config, _clock()) : const <Row>[],
    };
  }
}

/// Помощники связи для WebRTC. Пароль к TURN временный, сам секрет
/// в приложение не попадает (так его проверяет coturn).
List<Row> iceServers(Config config, DateTime now) {
  final secret = config.turnSecret;
  final until =
      now.add(const Duration(hours: 6)).millisecondsSinceEpoch ~/ 1000;
  final name = '$until:usta';
  return [
    if (config.stunUrls.isNotEmpty) {'urls': config.stunUrls},
    if (config.turnUrls.isNotEmpty && secret != null)
      {
        'urls': config.turnUrls,
        'username': name,
        'credential': base64.encode(
          Hmac(sha1, utf8.encode(secret)).convert(utf8.encode(name)).bytes,
        ),
      },
  ];
}
