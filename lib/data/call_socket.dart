import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'json.dart';

/// Соединение, по которому сервер сообщает о звонках. Тесты подменяют.
CallSocket Function() openCallSocket = WebCallSocket.new;

/// Соединение с сервером для звонков. Отдельно, чтобы в тестах подменить.
abstract class CallSocket {
  /// Сообщения сервера. Поток закончился: соединения больше нет.
  Stream<Json> get messages;

  /// Сервер не принял ключ входа, подключаться снова незачем.
  bool get isRejected;
  void send(Json message);
  Future<void> close();
}

/// Настоящее соединение, через WebSocket.
class WebCallSocket implements CallSocket {
  final _channel = WebSocketChannel.connect(
    Uri.parse('${api.url.replaceFirst('http', 'ws')}/calls/socket'),
  );

  @override
  late final Stream<Json> messages = _listen();

  Stream<Json> _listen() async* {
    try {
      await _channel.ready;
      await for (final data in _channel.stream) {
        yield jsonDecode(data as String) as Json;
      }
    } on Object {
      // Сервер выключен или связь пропала: подключимся ещё раз.
    }
  }

  @override
  bool get isRejected => _channel.closeCode == 4401;

  @override
  void send(Json message) => _channel.sink.add(jsonEncode(message));

  @override
  Future<void> close() async {
    try {
      await _channel.sink.close();
    } on Object {
      // Уже закрыто.
    }
  }
}
