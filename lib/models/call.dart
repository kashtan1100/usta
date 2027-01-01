import 'chat.dart';

/// Как идёт звонок. По порядку: назад он не возвращается.
enum CallState { ringing, connecting, talking, ended }

/// Чем кончился звонок.
enum CallResult {
  /// Поговорили.
  done,

  /// Не ответили.
  missed,
  declined,

  /// Звонящий передумал.
  cancelled,
  busy,

  /// У второго закрыто приложение.
  offline,

  /// Ответили, но звук так и не пошёл.
  failed,

  /// Ответили в другом окне.
  elsewhere,

  /// Связь пропала посреди разговора.
  lost,

  /// Нет доступа к микрофону.
  noMicrophone,

  /// Сервер отказал, причина отдельно.
  refused,
}

/// Звонок в том виде, в каком его отдал сервер.
class CallInfo {
  const CallInfo({
    required this.id,
    required this.peer,
    required this.state,
    required this.outgoing,
    this.result,
    this.ice = const [],
  });

  final int id;
  final ChatPeer peer;
  final CallState state;

  /// Позвонил я.
  final bool outgoing;

  /// Есть, когда закончился.
  final CallResult? result;

  /// Помощники связи для WebRTC.
  final List<Map<String, dynamic>> ice;
}

/// Звонок строкой в переписке.
class CallRecord {
  const CallRecord(this.result, this.duration);

  final CallResult result;

  /// Сколько говорили.
  final Duration duration;
}
