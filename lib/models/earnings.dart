import 'payment.dart';

/// Сколько мастер заработал через сервис. Вывести деньги пока нельзя:
/// [canWithdraw].
class Earnings {
  const Earnings({
    required this.earned,
    required this.waiting,
    required this.feeBps,
    required this.canWithdraw,
  });

  final MoneySum earned;

  /// Клиент заплатил, но работа ещё идёт или спор не решён.
  final MoneySum waiting;

  /// Комиссия в сотых процента: 100 это 1%.
  final int feeBps;
  final bool canWithdraw;
}

/// Заплатили клиенты, комиссия и остаток мастера.
class MoneySum {
  const MoneySum({
    required this.amount,
    required this.fee,
    required this.payout,
  });

  final int amount;
  final int fee;
  final int payout;
}

/// Деньги за одну запись.
class EarningItem {
  const EarningItem({
    required this.bookingId,
    required this.starts,
    required this.clientName,
    required this.task,
    this.travel,
    this.work,
  });

  final int bookingId;
  final DateTime starts;

  /// Может быть пустым.
  final String clientName;
  final String task;
  final Payment? travel;
  final Payment? work;
}
