import 'travel_zone.dart';

/// Дорога до адреса ещё до заявки: `GET /masters/<id>/travel`.
class TravelQuote {
  const TravelQuote({
    required this.level,
    required this.distanceKm,
    required this.beyondKm,
    required this.suggestedPrice,
    required this.canPay,
  });

  /// null: зоны у мастера нет.
  final TravelLevel? level;

  /// До середины ближайшего круга. null, если точки у адреса нет.
  final int? distanceKm;

  /// Сколько из [distanceKm] за пределами зоны.
  final int? beyondKm;

  /// Примерная плата. Есть, только когда ехать за пределы.
  final int? suggestedPrice;

  /// false: оплата не подключена, цену назвать не получится.
  final bool canPay;
}

/// Договор о плате за проезд в одной записи. Что сейчас можно сделать,
/// говорит сервер: `booking.can(...)`.
class Travel {
  const Travel({
    required this.isNegotiable,
    required this.agreed,
    this.distanceKm,
    this.beyondKm,
    this.price,
    this.offers = const [],
    this.offersLeft = 0,
    this.suggestedPrice,
    this.minPrice,
    this.maxPrice,
    this.chargeOnAccept = false,
    this.payment,
  });

  /// false: адрес в зоне, и всё как обычно.
  final bool isNegotiable;
  final bool agreed;
  final int? distanceKm;
  final int? beyondKm;

  /// О которой речь, или итоговая. 0: без доплаты, null: ещё не назвали.
  final int? price;

  /// Все названные цены по порядку.
  final List<TravelOffer> offers;

  /// Сколько цен ещё можно назвать, на двоих.
  final int offersLeft;

  /// Подсказка и пределы. Есть, только пока договариваются.
  final int? suggestedPrice;
  final int? minPrice;
  final int? maxPrice;

  /// Цену назвал клиент: мастер примет, и деньги сразу спишутся.
  final bool chargeOnAccept;

  /// Последняя попытка оплаты.
  final TravelPayment? payment;

  /// Цена, на которую можно согласиться. null: её ещё не назвали.
  int? get openPrice => agreed ? null : price;
}

class TravelOffer {
  const TravelOffer({
    required this.byMaster,
    required this.price,
    required this.at,
  });

  final bool byMaster;
  final int price;
  final DateTime at;
}

enum PaymentStatus {
  /// Списываем, ответа ещё нет.
  charging,
  failed,
  paid,

  /// Судьбу денег решит спор о неявке.
  disputed,

  /// Плата мастера.
  released,
  refunding,
  refunded,
}

class TravelPayment {
  const TravelPayment({
    required this.status,
    required this.amount,
    required this.isTest,
    this.refundUntil,
    this.refundAt,
  });

  final PaymentStatus status;
  final int amount;

  /// Денег на самом деле не списали.
  final bool isTest;

  /// До этого времени отмена вернёт деньги.
  final DateTime? refundUntil;

  /// Неявку отметили: тогда вернём сами, если мастер не откроет спор.
  final DateTime? refundAt;

  /// Вернёт ли деньги отмена прямо сейчас.
  bool isRefundable(DateTime now) => refundUntil?.isAfter(now) ?? false;
}
