import '../data/calls.dart';
import '../models/call.dart';
import '../models/chat.dart';
import 'error_labels.dart';
import 'formats.dart';
import 'translations.dart';

/// Звонок словами: на экране и строкой в переписке.
extension CallLabels on Translations {
  /// Что сейчас происходит: «Звоним», «00:42», «Не отвечает».
  String callStatus(Calls calls) => switch (calls.state) {
    CallState.ringing when calls.accepting => this('call.connecting'),
    CallState.ringing when !calls.outgoing => this('call.incoming'),
    CallState.ringing => this(
      calls.isRinging ? 'call.ringing' : 'call.calling',
    ),
    CallState.connecting => this('call.connecting'),
    CallState.talking when calls.reconnecting => this('call.reconnecting'),
    CallState.talking => clock(calls.elapsed, padded: true),
    CallState.ended => switch (calls.result) {
      CallResult.missed => this('call.noAnswer'),
      CallResult.declined => this('call.declined'),
      CallResult.busy => this('call.busy'),
      CallResult.offline => this('call.offline'),
      CallResult.failed => this('call.failed'),
      CallResult.lost => this('call.lost'),
      CallResult.noMicrophone => this('call.noMicrophone'),
      CallResult.refused => error(calls.error!),
      _ => this('call.ended'),
    },
  };

  /// Что с этим делать. null, если добавить нечего.
  String? callHint(Calls calls) => switch (calls.result) {
    CallResult.offline => this('call.offlineHint'),
    CallResult.noMicrophone => this('call.noMicrophoneHint'),
    CallResult.failed => this('call.failedHint'),
    _ => null,
  };

  /// Звонок в переписке: «Пропущенный звонок», «Звонок, 1:05».
  String callRecord(Message message) {
    final call = message.call!;
    if (call.result == CallResult.done) {
      return this('chat.callLog', {'duration': clock(call.duration)});
    }
    if (isMissed(message)) return this('chat.callMissed');
    return this(switch (call.result) {
      CallResult.declined => 'chat.callDeclined',
      CallResult.cancelled => 'chat.callCancelled',
      CallResult.failed => 'chat.callFailed',
      _ => 'chat.callNoAnswer',
    });
  }

  /// Звонили мне, и я об этом не знаю.
  bool isMissed(Message message) =>
      !message.fromMe &&
      const {
        CallResult.missed,
        CallResult.cancelled,
        CallResult.busy,
        CallResult.offline,
      }.contains(message.call?.result);
}
