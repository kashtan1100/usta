import 'avatar.dart';
import 'booking.dart';
import 'call.dart';
import 'master.dart';
import 'work.dart';

/// С кем переписка и кто в ней я. С одним человеком в одной роли она одна.
class ChatPeer {
  const ChatPeer({
    required this.toMe,
    required this.id,
    required this.name,
    this.avatar,
  });

  /// Я клиент и пишу мастеру.
  ChatPeer.master(Master master)
    : toMe = false,
      id = master.id,
      name = master.name,
      avatar = master.avatar;

  /// Второй участник записи.
  ChatPeer.booking(Booking booking)
    : toMe = booking.toMe,
      id = booking.toMe ? booking.clientId : booking.masterId,
      name = booking.toMe ? booking.clientName : booking.masterName,
      avatar = booking.toMe ? booking.clientAvatar : booking.masterAvatar;

  /// true: я мастер, пишу клиенту. Как в записях.
  final bool toMe;
  final int id;

  /// У клиента может быть пустым: при входе по номеру имя не спрашиваем.
  final String name;
  final Avatar? avatar;

  @override
  bool operator ==(Object other) =>
      other is ChatPeer && other.toMe == toMe && other.id == id;

  @override
  int get hashCode => Object.hash(toMe, id);
}

/// Отправляем, отправлено, не вышло.
enum MessageState { sending, sent, failed }

/// Сообщение: текст, рисунок или звонок.
class Message {
  const Message({
    required this.time,
    required this.fromMe,
    this.id,
    this.key,
    this.text = '',
    this.photo,
    this.call,
    this.state = MessageState.sent,
  });

  /// Номер на сервере. null, пока не отправлено.
  final int? id;

  /// Номер от приложения, есть только у своих. По нему сервер узнаёт повтор.
  final String? key;
  final DateTime time;
  final bool fromMe;
  final String text;

  /// Имя рисунка для `AppImage`.
  final String? photo;

  /// Звонок, который закончился. [fromMe]: звонил я.
  final CallRecord? call;
  final MessageState state;

  Message withState(MessageState state) => Message(
    id: id,
    key: key,
    time: time,
    fromMe: fromMe,
    text: text,
    photo: photo,
    state: state,
  );
}

/// Переписка в том виде, в каком её отдал сервер.
class ChatInfo {
  const ChatInfo({
    required this.peer,
    required this.last,
    required this.unread,
    this.work,
  });

  final ChatPeer peer;

  /// Работа, о которой спрашивают. Есть не всегда.
  final Work? work;
  final Message last;

  /// Сколько сообщений собеседника я ещё не видел.
  final int unread;
}
