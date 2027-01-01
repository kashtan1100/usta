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

/// Заплатили клиенты, комиссия и остаток мастера. Возвращённое вычтено.
class MoneySum {
  const MoneySum({
    required this.amount,
    required this.fee,
    required this.payout,
    this.labor = 0,
    this.materials = 0,
    this.travel = 0,
  });

  final int amount;

  /// Из чего сложился [amount].
  final int labor;
  final int materials;
  final int travel;
  final int fee;
  final int payout;
}

/// Чего ждут деньги мастера.
enum EarningWait {
  /// Мастер ещё не приехал.
  visit,

  /// Спор о неявке.
  dispute,

  /// Работа идёт.
  working,

  /// Клиент принимает работу. Промолчит: примется сама.
  acceptance,

  /// Клиент сообщил о проблеме или мастер не закончил, решают.
  problem,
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
    this.wait,
    this.waitUntil,
  });

  final int bookingId;
  final DateTime starts;

  /// Может быть пустым.
  final String clientName;
  final String task;
  final Payment? travel;

  /// За работу со всеми дополнениями.
  final Payment? work;

  /// Почему деньги ещё не у мастера. null: ждать нечего.
  final EarningWait? wait;

  /// До какого времени ждать. null, если неизвестно.
  final DateTime? waitUntil;
}
