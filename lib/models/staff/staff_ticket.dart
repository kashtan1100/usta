import '../booking.dart';
import '../chat.dart';
import '../support.dart';
import 'staff_role.dart';

/// Какие обращения показать. Имена те же, что на сервере.
enum TicketList {
  /// Никто не взял. Первый тот, кто ждёт дольше.
  fresh('new'),
  mine('mine'),

  /// Взяли другие.
  others('others'),
  closed('closed');

  const TicketList(this.path);

  final String path;

  String get labelKey => 'staff.tickets.$name';
}

/// Сколько обращений ждёт.
typedef TicketCounts = ({int fresh, int mine, int mineUnread});

/// Обращение, каким его видит сотрудник.
class StaffTicketInfo {
  const StaffTicketInfo({
    required this.id,
    required this.byMaster,
    required this.topic,
    required this.state,
    required this.createdAt,
    required this.userId,
    required this.userName,
    required this.last,
    required this.unread,
    this.assignee,
    this.booking,
    this.waitingSince,
  });

  final int id;

  /// Человек пишет как мастер.
  final bool byMaster;
  final SupportTopic topic;
  final TicketState state;
  final DateTime createdAt;
  final int userId;

  /// Может быть пустым.
  final String userName;

  /// Кто отвечает. null: никто не взял.
  final StaffName? assignee;
  final StaffTicketBooking? booking;

  /// С какого времени человек ждёт ответа. null: не ждёт.
  final DateTime? waitingSince;

  /// Последнее сообщение, заметки тоже.
  final Message last;
  final int unread;

  bool get isClosed => state == TicketState.closed;
}

/// Заказ, о котором обращение.
class StaffTicketBooking {
  const StaffTicketBooking({
    required this.id,
    required this.task,
    required this.startsAt,
    this.status,
  });

  final int id;
  final String task;
  final DateTime startsAt;
  final BookingStatus? status;
}

/// Что нужно знать рядом с перепиской.
class TicketCase {
  const TicketCase({
    this.hasDispute = false,
    this.hasProblem = false,
    this.others = const [],
    this.events = const [],
  });

  /// По заказу идёт спор о неявке или проблема с работой.
  final bool hasDispute;
  final bool hasProblem;

  /// Другие обращения этого человека.
  final List<OtherTicket> others;
  final List<TicketEvent> events;
}

typedef OtherTicket = ({
  int id,
  SupportTopic topic,
  TicketState state,
  DateTime createdAt,
});

/// Кто взял, передал, закрыл. [by] null: сам человек.
typedef TicketEvent = ({String kind, String? by, String? to, DateTime at});
