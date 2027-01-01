import 'chat.dart';

/// О чём обращение. Имена те же, что на сервере.
enum SupportTopic {
  booking,
  payment,
  noShow,
  work,
  account,
  app,
  other;

  String get labelKey => 'support.topic.$name';
}

/// Чей ход в обращении.
enum TicketState {
  /// Ждём поддержку.
  support,

  /// Поддержка ответила, ждёт человека.
  user,
  closed,
}

/// Обращение в поддержку в том виде, в каком его отдал сервер.
class TicketInfo {
  const TicketInfo({
    required this.id,
    required this.topic,
    required this.state,
    required this.createdAt,
    required this.last,
    required this.unread,
    this.agent,
    this.booking,
  });

  final int id;
  final SupportTopic topic;
  final TicketState state;
  final DateTime createdAt;
  final Message last;

  /// Сколько ответов человек ещё не видел.
  final int unread;

  /// Имя сотрудника. null: обращение ещё никто не взял.
  final String? agent;

  /// Запись, о которой речь. Есть не всегда.
  final TicketBooking? booking;

  bool get isClosed => state == TicketState.closed;
}

/// Запись, о которой обращение: чтобы человек не объяснял заново.
class TicketBooking {
  const TicketBooking({
    required this.id,
    required this.task,
    required this.startsAt,
  });

  final int id;
  final String task;
  final DateTime startsAt;
}
