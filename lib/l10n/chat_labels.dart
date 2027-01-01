import '../models/chat.dart';
import 'call_labels.dart';
import 'translations.dart';

/// Переписка словами.
extension ChatLabels on Translations {
  /// Имя собеседника. Клиент мог его не указать.
  String peerName(ChatPeer peer) =>
      peer.name.isEmpty ? this('booking.client') : peer.name;

  /// Сообщение одной строкой, для списка переписок.
  String messageSummary(Message message) {
    if (message.call != null) return callRecord(message);
    final text = message.photo == null ? message.text : this('common.photo');
    return message.state == MessageState.failed
        ? '${this('chat.failed')}: $text'
        : text;
  }
}
