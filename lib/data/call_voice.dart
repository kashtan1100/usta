import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'json.dart';

/// Голос одного звонка. Тесты подменяют: микрофона там нет.
CallVoice Function() createCallVoice = WebRtcVoice.new;

/// Динамик выбирают только телефоны: браузер и Windows играют туда,
/// куда настроено в системе.
bool get canChooseSpeaker =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Микрофона нет или его не разрешили.
class NoMicrophone implements Exception {
  const NoMicrophone();
}

/// Голос одного звонка. Отдельно, чтобы в тестах подменить.
abstract class CallVoice {
  /// Настройки связи для второй стороны, передать через сервер.
  void Function(Json data)? onSignal;

  /// Звук пошёл (true) или прервался (false).
  void Function(bool connected)? onConnected;

  /// Спрашивает разрешение. Не дали: [NoMicrophone].
  Future<void> openMicrophone();

  /// [outgoing]: начинает тот, кто звонит.
  Future<void> connect(List<Json> ice, {required bool outgoing});

  /// Настройки связи от второй стороны.
  Future<void> receive(Json data);
  void setMicrophone(bool on);

  /// Громкая связь.
  Future<void> setSpeaker(bool on);
  Future<void> close();
}

/// Голос идёт прямо между приложениями и зашифрован (WebRTC).
class WebRtcVoice extends CallVoice {
  MediaStream? _microphone;
  RTCPeerConnection? _connection;

  /// Браузер играет чужой голос только через свой проигрыватель.
  RTCVideoRenderer? _player;
  bool _outgoing = false;
  bool _closed = false;

  /// Пришло раньше, чем мы были готовы.
  final _early = <Json>[];
  final _candidates = <RTCIceCandidate>[];
  bool _hasRemote = false;

  /// Сообщения разбираем по одному: порядок важен.
  Future<void> _queue = Future.value();

  @override
  Future<void> openMicrophone() async {
    try {
      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
      // Пока спрашивали, звонок закончился.
      if (_closed) {
        await _release(stream);
        return;
      }
      _microphone = stream;
    } on Object {
      throw const NoMicrophone();
    }
  }

  @override
  Future<void> connect(List<Json> ice, {required bool outgoing}) async {
    _outgoing = outgoing;
    final connection = await createPeerConnection({'iceServers': ice});
    if (_closed) return connection.close();
    connection
      ..onIceCandidate = (candidate) {
        if (candidate.candidate != null) {
          onSignal?.call({'candidate': candidate.toMap()});
        }
      }
      ..onConnectionState = _onState
      ..onTrack = (event) => unawaited(_play(event.streams.firstOrNull));
    final microphone = _microphone!;
    for (final track in microphone.getAudioTracks()) {
      await connection.addTrack(track, microphone);
    }
    if (_closed) return;
    _connection = connection;
    if (outgoing) await _offer();
    final early = [..._early];
    _early.clear();
    for (final data in early) {
      await receive(data);
    }
  }

  /// Предлагает второй стороне, как соединиться. [restart]: связь пропала.
  Future<void> _offer({bool restart = false}) async {
    final connection = _connection!;
    final offer = await connection.createOffer({
      if (restart) 'iceRestart': true,
    });
    await connection.setLocalDescription(offer);
    onSignal?.call({'description': offer.toMap()});
  }

  void _onState(RTCPeerConnectionState state) {
    if (_closed) return;
    switch (state) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        onConnected?.call(true);
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        onConnected?.call(false);
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        onConnected?.call(false);
        // Сменилась сеть: ищем новый путь. Начинает одна сторона.
        if (_outgoing) {
          unawaited(_offer(restart: true).then((_) {}, onError: (_) {}));
        }
      default:
    }
  }

  Future<void> _play(MediaStream? stream) async {
    if (stream == null || !kIsWeb || _closed) return;
    final player = _player ??= RTCVideoRenderer();
    await player.initialize();
    if (!_closed) player.srcObject = stream;
  }

  @override
  Future<void> receive(Json data) => _queue = _queue.then((_) async {
    final connection = _connection;
    if (_closed) return;
    if (connection == null) {
      _early.add(data);
      return;
    }
    try {
      await _apply(connection, data);
    } on Object catch (error) {
      // Не соединимся: сервер закончит звонок по времени.
      debugPrint('Звонок: $error');
    }
  });

  /// Применяет настройки второй стороны.
  Future<void> _apply(RTCPeerConnection connection, Json data) async {
    if (data['description'] case final Map<dynamic, dynamic> map) {
      final type = map['type'] as String;
      await connection.setRemoteDescription(
        RTCSessionDescription(map['sdp'] as String, type),
      );
      _hasRemote = true;
      for (final candidate in _candidates) {
        await connection.addCandidate(candidate);
      }
      _candidates.clear();
      if (type != 'offer') return;
      final answer = await connection.createAnswer();
      await connection.setLocalDescription(answer);
      onSignal?.call({'description': answer.toMap()});
    } else if (data['candidate'] case final Map<dynamic, dynamic> map) {
      final candidate = RTCIceCandidate(
        map['candidate'] as String?,
        map['sdpMid'] as String?,
        map['sdpMLineIndex'] as int?,
      );
      _hasRemote
          ? await connection.addCandidate(candidate)
          : _candidates.add(candidate);
    }
  }

  @override
  void setMicrophone(bool on) {
    for (final track in _microphone?.getAudioTracks() ?? const []) {
      track.enabled = on;
    }
  }

  @override
  Future<void> setSpeaker(bool on) => Helper.setSpeakerphoneOn(on);

  @override
  Future<void> close() async {
    _closed = true;
    final microphone = _microphone;
    _microphone = null;
    try {
      _player?.srcObject = null;
      await _player?.dispose();
      await _connection?.close();
    } on Object catch (error) {
      debugPrint('Звонок: $error');
    }
    // В любом случае: иначе значок микрофона останется гореть.
    if (microphone != null) await _release(microphone);
  }

  /// Выключает микрофон.
  Future<void> _release(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      await track.stop();
    }
    await stream.dispose();
  }
}
