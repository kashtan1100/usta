import '../models/chat.dart';
import 'translations.dart';

extension ChatLabels on Translations {
  /// Имя собеседника. Клиент мог его не указать.
  String peerName(ChatPeer peer) =>
      peer.name.isEmpty ? this('booking.client') : peer.name;

  /// Сообщение одной строкой, для списка переписок.
  String messageSummary(Message message) {
    final text = message.photo == null ? message.text : this('common.photo');
    return message.state == MessageState.failed
        ? '${this('chat.failed')}: $text'
        : text;
  }
}
