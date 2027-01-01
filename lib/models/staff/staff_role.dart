/// Кто этот сотрудник. Имена те же, что на сервере.
///
/// Роль нужна, только чтобы не показывать лишнего. Можно ли действие на самом
/// деле, каждый раз решает сервер.
enum StaffRole {
  /// Возвращает деньги и блокирует в своих пределах.
  moderator,

  /// Без пределов. Назначает сотрудников.
  admin;

  String get labelKey => 'staff.role.$name';
}

/// Сотрудник, который вошёл в панель.
class StaffMe {
  const StaffMe({
    required this.id,
    required this.role,
    required this.name,
    this.limits,
  });

  final int id;
  final StaffRole role;

  /// Имя для людей: его видят в ответах поддержки.
  final String name;

  /// null у админа: пределов нет.
  final StaffLimits? limits;

  bool get isAdmin => role == StaffRole.admin;
}

/// Сколько модератору ещё можно.
class StaffLimits {
  const StaffLimits({
    required this.refundMax,
    required this.refundDayMax,
    required this.refundDayLeft,
    required this.blockDays,
    required this.viewsPerDay,
    required this.viewsLeft,
  });

  /// По одному заказу и за сутки, сум.
  final int refundMax;
  final int refundDayMax;
  final int refundDayLeft;

  /// Не дольше, дней.
  final int blockDays;

  /// Просмотры телефонов, адресов и переписки за сутки.
  final int viewsPerDay;
  final int viewsLeft;
}

/// Сколько чего ждёт сотрудника.
class StaffSummary {
  const StaffSummary({
    required this.noShows,
    required this.workProblems,
    required this.needHands,
    required this.stuckPayments,
    required this.blocked,
    required this.newTickets,
    required this.myUnread,
  });

  final int noShows;
  final int workProblems;

  /// Заказы, где один из двоих заблокирован и сам уже ничего не сделает.
  final int needHands;
  final int stuckPayments;
  final int blocked;

  /// Обращения, которые никто не взял.
  final int newTickets;

  /// Непрочитанное в моих обращениях.
  final int myUnread;
}

/// Сотрудник в списке команды и тот, кому передают обращение.
class StaffMember {
  const StaffMember({
    required this.id,
    required this.name,
    required this.role,
    this.since,
    this.openTickets = 0,
  });

  final int id;
  final String name;
  final StaffRole role;
  final DateTime? since;

  /// Сколько обращений сейчас на нём.
  final int openTickets;
}

/// Кто из сотрудников это сделал.
typedef StaffName = ({int id, String name});
