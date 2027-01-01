import 'dart:async';

import 'package:usta/data/call_socket.dart';
import 'package:usta/data/call_sounds.dart';
import 'package:usta/data/call_voice.dart';

/// Соединение звонков без сети. Сообщения сервера шлёт [emit].
class FakeCallSocket implements CallSocket {
  FakeCallSocket(this._onSend);

  final void Function(FakeCallSocket socket, Map<String, dynamic> message)
  _onSend;
  final _messages = StreamController<Map<String, dynamic>>();

  @override
  bool isRejected = false;

  bool get isClosed => _messages.isClosed;

  void emit(Map<String, dynamic> message) {
    if (!isClosed) _messages.add(message);
  }

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  @override
  void send(Map<String, dynamic> message) => _onSend(this, message);

  @override
  Future<void> close() async {
    if (!isClosed) unawaited(_messages.close());
  }
}

/// Голос без микрофона: помнит, что с ним делали.
class FakeVoice extends CallVoice {
  FakeVoice({this.hasMicrophone = true});

  final bool hasMicrophone;
  bool? outgoing;
  bool microphone = true;
  bool speaker = false;
  bool isClosed = false;
  final received = <Map<String, dynamic>>[];

  @override
  Future<void> openMicrophone() async {
    if (!hasMicrophone) throw const NoMicrophone();
  }

  @override
  Future<void> connect(
    List<Map<String, dynamic>> ice, {
    required bool outgoing,
  }) async => this.outgoing = outgoing;

  @override
  Future<void> receive(Map<String, dynamic> data) async => received.add(data);

  @override
  void setMicrophone(bool on) => microphone = on;

  @override
  Future<void> setSpeaker(bool on) async => speaker = on;

  @override
  Future<void> close() async => isClosed = true;
}

/// Какой звук сейчас играет: `ring`, `ringback` или null.
class FakeSounds extends CallSounds {
  String? playing;

  @override
  Future<void> ring() async => playing = 'ring';

  @override
  Future<void> ringback() async => playing = 'ringback';

  @override
  Future<void> stop() async => playing = null;
}
