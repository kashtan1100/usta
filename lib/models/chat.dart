import 'master.dart';
import 'order.dart';
import 'work.dart';

/// Одна запись в переписке. [fromMe]: от клиента, иначе от мастера.
sealed class Message {
  const Message({required this.time, required this.fromMe});

  final DateTime time;
  final bool fromMe;
}

class TextMessage extends Message {
  const TextMessage(this.text, {required super.time, required super.fromMe});

  final String text;
}

/// [photo]: имя рисунка для `AppImage`.
class PhotoMessage extends Message {
  const PhotoMessage(this.photo, {required super.time, required super.fromMe});

  final String photo;
}

/// Отметка о звонке, который уже закончился.
class CallMessage extends Message {
  const CallMessage(
    this.duration, {
    required super.time,
    required super.fromMe,
  });

  final Duration duration;
}

/// Отправленная заявка.
class OrderMessage extends Message {
  const OrderMessage(this.order, {required super.time, required super.fromMe});

  final Order order;
}

/// Переписка с одним мастером. Менять только через `chats`
/// (`lib/data/chats.dart`), иначе экраны не обновятся.
class Chat {
  Chat({
    required this.master,
    this.work,
    List<Message>? messages,
    this.unread = 0,
  }) : messages = messages ?? [];

  final Master master;

  /// Работа, о которой спрашивают. Есть не всегда.
  final Work? work;

  /// Сначала старые.
  final List<Message> messages;
  int unread;

  /// Набранное, но не отправленное.
  String draft = '';
}
