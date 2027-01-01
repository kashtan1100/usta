import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../models/call.dart';
import '../models/chat.dart';
import 'api.dart';
import 'call_socket.dart';
import 'call_sounds.dart';
import 'call_voice.dart';
import 'chats.dart';
import 'json.dart';
import 'session.dart';

/// Звонки голосом: и мои, и ко мне. Кто кому может звонить и чем кончился
/// звонок, решает сервер. Звонок всегда один.
///
/// Пока человек вошёл и приложение открыто, держим соединение с сервером,
/// иначе входящего не узнать. Показывает звонок `CallHost`.
final calls = Calls();

/// Звонок голосом: один на всё приложение, мой или ко мне.
class Calls extends ChangeNotifier {
  /// По этому имени сервер отличает окна одного человека.
  static final _device = [
    for (var i = 0; i < 8; i++)
      Random.secure().nextInt(0x10000).toRadixString(16).padLeft(4, '0'),
  ].join();

  ChatPeer? _peer;
  CallState _state = CallState.ended;
  CallResult? _result;
  ApiException? _error;
  bool _outgoing = false;
  bool _accepting = false;
  bool _minimized = false;
  bool _inChat = false;
  bool _microphone = true;
  bool _speaker = false;
  bool _reconnecting = false;

  /// Номер на сервере. null, пока он ещё не ответил.
  int? _id;
  CallVoice? _voice;
  bool _voiceStarted = false;
  DateTime? _talkingSince;
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  Timer? _lostTimer;
  Timer? _closeTimer;

  /// Ответ, который опоздал, к новому звонку не относится.
  int _attempt = 0;

  /// Позвонили, пока мы сами набирали кого-то.
  CallInfo? _waiting;

  /// С кем звонок. null, если его нет.
  ChatPeer? get peer => _peer;
  CallState get state => _state;

  /// Чем кончился. Экран ещё открыт, чтобы это прочитали.
  CallResult? get result => _result;

  /// Почему отказал сервер, для [CallResult.refused].
  ApiException? get error => _error;

  /// Звоню я.
  bool get outgoing => _outgoing;

  /// Звонят мне, и я ещё не ответил.
  bool get isIncoming =>
      _peer != null && !_outgoing && _state == CallState.ringing && !_accepting;

  /// Уже нажали «Ответить», ждём микрофон и сервер.
  bool get accepting => _accepting;

  /// Сервер позвал второго. Раньше гудков быть не должно.
  bool get isRinging => _id != null;

  /// Звук прервался, ищем связь.
  bool get reconnecting => _reconnecting;

  /// Экран звонка свернули, разговор идёт.
  bool get minimized => _minimized;

  /// Звонок начали из этой самой переписки: второй раз её не открывать.
  bool get inChat => _inChat;

  /// Сколько говорим. До начала разговора ноль.
  Duration get elapsed => _elapsed;
  bool get microphone => _microphone;
  bool get speaker => _speaker;

  /// Звонок идёт, хоть и без ответа.
  bool get _isLive => _peer != null && _state != CallState.ended;

  // Кнопки

  /// Звонит. Если звонок уже идёт, возвращает к нему.
  Future<void> start(ChatPeer peer, {bool inChat = false}) async {
    if (_isLive) return restore();
    final attempt = _begin(peer, outgoing: true, inChat: inChat);
    if (!await _openMicrophone(attempt)) return;
    try {
      await _ready();
      final json = await session.request('POST', '/calls', {
        'peer': peer.toMe ? 'client' : 'master',
        'id': peer.id,
        'device': _device,
      }) as Json;
      final call = callFromJson(json);
      if (attempt != _attempt) {
        // Передумали, пока сервер отвечал.
        unawaited(_sendEnd(call.id));
        return;
      }
      _apply(call);
    } on ApiException catch (error) {
      if (attempt != _attempt) return;
      final waiting = _waiting;
      _finish(CallResult.refused, error: error);
      if (error.code == 'callExists' && waiting != null) _show(waiting);
    }
  }

  /// Ответить на входящий.
  Future<void> accept() async {
    final id = _id;
    if (!isIncoming || id == null) return;
    _accepting = true;
    unawaited(callSounds.stop());
    notifyListeners();
    final attempt = _attempt;
    if (!await _openMicrophone(attempt)) {
      unawaited(_sendEnd(id));
      return;
    }
    try {
      await _ready();
      final json = await session.request('POST', '/calls/$id/accept', {
        'device': _device,
      }) as Json;
      if (attempt == _attempt) _apply(callFromJson(json));
    } on ApiException catch (error) {
      if (attempt == _attempt) _finish(CallResult.refused, error: error);
    }
  }

  /// Отклонить, отменить или закончить: одна красная кнопка.
  void end() {
    if (!_isLive) return dismiss();
    final id = _id;
    if (id != null) unawaited(_sendEnd(id));
    _finish(null);
  }

  /// Прочитали, чем кончилось.
  void dismiss() {
    if (_isLive || _peer == null) return;
    _closeTimer?.cancel();
    _peer = null;
    _minimized = false;
    notifyListeners();
  }

  void toggleMicrophone() {
    _microphone = !_microphone;
    _voice?.setMicrophone(_microphone);
    notifyListeners();
  }

  void toggleSpeaker() {
    _speaker = !_speaker;
    unawaited(_voice?.setSpeaker(_speaker).then((_) {}, onError: (_) {}));
    notifyListeners();
  }

  /// Убрать экран звонка. Разговор идёт дальше, сверху остаётся полоса.
  void minimize() {
    if (!_isLive || isIncoming || _minimized) return;
    _minimized = true;
    notifyListeners();
  }

  /// Вернуть экран звонка.
  void restore() {
    if (!_minimized) return;
    _minimized = false;
    notifyListeners();
  }

  // Ход звонка

  /// Готовит новый звонок и возвращает номер попытки: по нему видно, что ответ
  /// опоздал.
  int _begin(ChatPeer peer, {required bool outgoing, bool inChat = false}) {
    _closeTimer?.cancel();
    _peer = peer;
    _state = CallState.ringing;
    _outgoing = outgoing;
    _inChat = inChat;
    _id = null;
    _result = null;
    _error = null;
    _accepting = false;
    _minimized = false;
    _microphone = true;
    _speaker = false;
    _reconnecting = false;
    _voiceStarted = false;
    _talkingSince = null;
    _elapsed = Duration.zero;
    notifyListeners();
    return ++_attempt;
  }

  /// Просит микрофон. false: не дали или звонок уже другой.
  Future<bool> _openMicrophone(int attempt) async {
    final voice = _voice = createCallVoice()
      ..onSignal = (data) {
        final id = _id;
        if (attempt == _attempt && id != null) {
          _send({'type': 'signal', 'callId': id, 'data': data});
        }
      }
      ..onConnected = (connected) {
        if (attempt == _attempt) _onSound(connected);
      };
    try {
      await voice.openMicrophone();
    } on NoMicrophone {
      if (attempt == _attempt) _finish(CallResult.noMicrophone);
      return false;
    }
    return attempt == _attempt;
  }

  /// Голос появился или пропал.
  void _onSound(bool connected) {
    _lostTimer?.cancel();
    if (connected) {
      _send({'type': 'connected', 'callId': _id});
    } else if (_state == CallState.talking) {
      _lostTimer = Timer(const Duration(seconds: 15), () {
        final id = _id;
        if (id != null) unawaited(_sendEnd(id, isLost: true));
        _finish(CallResult.lost);
      });
    }
    final reconnecting = !connected && _state == CallState.talking;
    if (reconnecting == _reconnecting) return;
    _reconnecting = reconnecting;
    notifyListeners();
  }

  /// Новости о звонке: событие или ответ на запрос, в любом порядке.
  void _apply(CallInfo call) {
    if (_waiting?.id == call.id && call.state != CallState.ringing) {
      _waiting = null;
    }
    final isMine = _isLive && (_id == call.id || _id == null && _fits(call));
    if (!isMine) {
      if (call.state != CallState.ringing || call.outgoing) return;
      // Сами набираем: сервер решит, чей звонок пришёл раньше.
      _isLive ? _waiting = call : _show(call);
      return;
    }
    final isNew = _id == null;
    _id = call.id;
    if (call.state == CallState.ended) return _finish(call.result);
    // Запоздавшее «звонит» после ответа ничего не меняет.
    if (call.state.index < _state.index) return;
    final isChanged = isNew || call.state != _state;
    _state = call.state;
    if (call.state == CallState.ringing) {
      if (isNew && _outgoing) unawaited(callSounds.ringback());
    } else {
      unawaited(callSounds.stop());
      if (!_voiceStarted) {
        _voiceStarted = true;
        unawaited(_connect(call));
      }
    }
    if (call.state == CallState.talking && _talkingSince == null) {
      _talkingSince = clock.now();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
    if (isChanged) notifyListeners();
  }

  /// Это ответ на мой набор, номера которого ещё не знаем. Вызов навстречу
  /// подходит, только когда сервер уже соединил нас.
  bool _fits(CallInfo call) =>
      call.peer == _peer && (call.outgoing || call.state != CallState.ringing);

  /// Соединяет голос двух устройств.
  Future<void> _connect(CallInfo call) async {
    try {
      await _voice?.connect(call.ice, outgoing: call.outgoing);
      await _voice?.setSpeaker(_speaker);
    } on Object catch (error) {
      // Не соединимся: сервер закончит звонок по времени.
      debugPrint('Звонок: $error');
    }
  }

  /// Ко мне звонят: показать экран и включить мелодию.
  void _show(CallInfo call) {
    _waiting = null;
    _begin(call.peer, outgoing: false);
    _id = call.id;
    unawaited(callSounds.ring());
    notifyListeners();
  }

  void _tick() {
    // Не по числу тиков: свёрнутое окно браузер будит реже.
    _elapsed = clock.now().difference(_talkingSince!);
    notifyListeners();
  }

  /// [result] null: закончил я сам, читать нечего.
  void _finish(CallResult? result, {ApiException? error}) {
    if (!_isLive) return;
    _attempt++;
    _timer?.cancel();
    _lostTimer?.cancel();
    unawaited(callSounds.stop());
    unawaited(_voice?.close());
    _voice = null;
    _waiting = null;
    _state = CallState.ended;
    _reconnecting = false;
    _result = result;
    _error = error;
    // Звонили мне, и я не успел: об этом скажет переписка.
    final isQuiet =
        result == null ||
        result == CallResult.elsewhere ||
        !_outgoing &&
            (result == CallResult.missed || result == CallResult.cancelled);
    if (isQuiet) {
      _peer = null;
      _minimized = false;
    } else if (result == CallResult.done || _minimized) {
      _closeTimer = Timer(const Duration(seconds: 2), dismiss);
    }
    notifyListeners();
    // В переписке появится строка о звонке.
    unawaited(chats.load());
  }

  /// Говорит серверу, что звонок закончен.
  Future<void> _sendEnd(int id, {bool isLost = false}) async {
    try {
      await session.request('POST', '/calls/$id/end', {'lost': isLost});
    } on ApiException {
      // Не дошло: сервер закончит сам, когда пропадёт соединение.
    }
  }

  // Соединение с сервером

  CallSocket? _socket;
  bool _attached = false;
  bool _isReady = false;
  int? _owner;
  int _failures = 0;
  Timer? _retry;
  Completer<void>? _waitReady;

  /// Начинает слушать звонки. Зовёт `CallHost`, пока приложение открыто.
  void attach() {
    if (_attached) return;
    _attached = true;
    session.addListener(_onSession);
    _onSession();
  }

  /// Приложение закрывают: пусть второй не ждёт, пока связь «вернётся».
  void leave() => _send({'type': 'leave'});

  void detach() {
    _attached = false;
    session.removeListener(_onSession);
    _disconnect();
  }

  /// Вошли, вышли или сменили аккаунт: соединение нужно другое.
  /// Заблокированному не звонят.
  void _onSession() {
    final owner = session.block == null ? session.account?.id : null;
    if (owner == _owner) return;
    _owner = owner;
    _disconnect();
    if (_isLive) _finish(null);
    if (owner != null) _open();
  }

  /// Закрывает соединение и больше не пробует.
  void _disconnect() {
    _retry?.cancel();
    final socket = _socket;
    _socket = null;
    _isReady = false;
    unawaited(socket?.close());
  }

  /// Соединяется с сервером, чтобы слышать входящие.
  void _open() {
    final token = session.token;
    if (!_attached || token == null) return;
    final socket = _socket = openCallSocket();
    socket.messages.listen(
      (message) {
        if (socket == _socket) _receive(message);
      },
      onDone: () {
        if (socket == _socket) _onClosed(socket);
      },
      onError: (Object _) {},
    );
    socket.send({'token': token, 'device': _device});
  }

  /// Связь с сервером пропала: попробуем снова.
  void _onClosed(CallSocket socket) {
    _socket = null;
    _isReady = false;
    // Ключ не приняли. Вышел ли человек, решает ответ `/me`: если вход в силе
    // (заблокирован или связь пропала), попробуем снова, но не сразу.
    if (socket.isRejected) {
      unawaited(session.refresh());
      _retry = Timer(_rejectedWait, _open);
      return;
    }
    final wait = min(30, 1 << min(_failures++, 5));
    _retry = Timer(Duration(seconds: wait), _open);
  }

  static const _rejectedWait = Duration(minutes: 1);

  /// Ждёт соединения: без него сервер не сможет ответить.
  Future<void> _ready() async {
    if (_isReady) return;
    if (_socket == null) {
      _retry?.cancel();
      _open();
    }
    final ready = _waitReady ??= Completer<void>();
    try {
      await ready.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      throw const ApiException(ApiException.offline);
    }
  }

  void _send(Json message) {
    if (_isReady) _socket?.send(message);
  }

  /// Сообщение сервера о звонке.
  void _receive(Json message) {
    final call = message['call'] as Json?;
    switch (message['type']) {
      case 'ready':
        _isReady = true;
        _failures = 0;
        _waitReady?.complete();
        _waitReady = null;
        if (call != null) {
          _apply(callFromJson(call));
        } else if (_isLive && _id != null) {
          // Пока связи не было, звонок закончился.
          _finish(isIncoming ? null : CallResult.lost);
        }
      case 'call' when call != null:
        _apply(callFromJson(call));
      case 'signal' when message['callId'] == _id:
        unawaited(_voice?.receive(message['data'] as Json));
    }
  }

  /// Для тестов: никто не звонит и не звонил.
  void reset() {
    _finish(null);
    _closeTimer?.cancel();
    _peer = null;
    _result = null;
    _waiting = null;
    _owner = null;
    _failures = 0;
    _disconnect();
  }
}
