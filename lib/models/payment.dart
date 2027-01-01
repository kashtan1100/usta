enum PaymentStatus {
  /// Списываем, ответа ещё нет.
  charging,
  failed,
  paid,

  /// Судьбу денег решит спор.
  disputed,

  /// Плата мастера.
  released,
  refunding,
  refunded,
}

/// Последняя попытка оплаты: за проезд или за работу.
class Payment {
  const Payment({
    required this.status,
    required this.amount,
    required this.isTest,
    this.fee,
    this.payout,
    this.paidAt,
    this.refundUntil,
    this.refundAt,
  });

  final PaymentStatus status;

  /// Сколько платит клиент.
  final int amount;

  /// Денег на самом деле не списали.
  final bool isTest;

  /// Комиссия сервиса и сколько останется мастеру. Знает только мастер,
  /// у клиента null. Деньги вернули: оба 0.
  final int? fee;
  final int? payout;
  final DateTime? paidAt;

  /// До этого времени отмена вернёт деньги. Только у платы за проезд.
  final DateTime? refundUntil;

  /// Неявку отметили: тогда вернём сами, если мастер не откроет спор.
  final DateTime? refundAt;

  /// Вернёт ли деньги отмена прямо сейчас.
  bool isRefundable(DateTime now) => refundUntil?.isAfter(now) ?? false;
}
