import 'payment.dart';
import 'travel_zone.dart';

export 'payment.dart';

/// Дорога до адреса ещё до заявки: `GET /masters/<id>/travel`.
class TravelQuote {
  const TravelQuote({
    required this.level,
    required this.distanceKm,
    required this.beyondKm,
    required this.suggestedPrice,
    required this.canPay,
    this.onlyZone = false,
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

  /// Мастер работает только в своём районе и не договаривается.
  final bool onlyZone;
}

/// Договор о плате за проезд в одной записи. Что сейчас можно сделать,
/// говорит сервер: `booking.can(...)`.
class Travel {
  const Travel({
    required this.isNegotiable,
    required this.agreed,
    this.level,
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

  /// Где адрес относительно зоны. Решил сервер по точному адресу, поэтому
  /// по примерному кругу на карте не пересчитывать.
  final TravelLevel? level;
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
  final Payment? payment;

  /// Цена, на которую можно согласиться. null: её ещё не назвали.
  int? get openPrice => agreed ? null : price;
}

/// Цена за проезд, которую назвала одна сторона.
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
