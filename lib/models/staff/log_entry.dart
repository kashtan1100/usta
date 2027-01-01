import 'staff_role.dart';

/// Запись журнала: кто из сотрудников что сделал и зачем. Стереть её нельзя.
class LogEntry {
  const LogEntry({
    required this.id,
    required this.action,
    required this.at,
    this.by,
    this.byRole,
    this.bookingId,
    this.userId,
    this.before = const {},
    this.after = const {},
    this.reason = '',
  });

  final int id;

  /// `user.block`, `payment.refund`... Новое действие может появиться
  /// на сервере раньше, чем в приложении.
  final String action;
  final DateTime at;

  /// null: команда на сервере, например назначение первого админа.
  final StaffName? by;
  final StaffRole? byRole;
  final int? bookingId;
  final int? userId;

  /// Что было и что стало.
  final Map<String, Object?> before;
  final Map<String, Object?> after;
  final String reason;
}
