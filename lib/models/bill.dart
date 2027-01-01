import 'payment.dart';

/// Счёт за работу в одной записи. Есть, когда мастер на месте или уже
/// закончил. Что сейчас можно сделать, говорит сервер: `booking.can(...)`.
class Bill {
  const Bill({
    this.price,
    this.materials = 0,
    this.accepted = false,
    this.byMaster,
    this.masterTurn,
    this.offers = const [],
    this.offersLeft = 0,
    this.minPrice,
    this.maxPrice,
    this.openUntil,
    this.payFrom,
    this.payBy,
    this.isOverdue = false,
    this.payment,
    this.problem,
  });

  /// Сумма, о которой речь. null: мастер её ещё не назвал, и клиент может
  /// ввести свою и сразу заплатить.
  final int? price;

  /// Сколько из [price] это материалы: с них комиссии нет.
  final int materials;

  /// Мастер согласился на сумму клиента.
  final bool accepted;

  /// Кто назвал [price]. null, если никто.
  final bool? byMaster;

  /// Чей ответ ждём: true мастера, false клиента, null ничей.
  final bool? masterTurn;
  final List<BillOffer> offers;

  /// Сколько раз мастер ещё может назвать цену.
  final int offersLeft;

  /// Пределы суммы. Есть, только пока не оплачено.
  final int? minPrice;
  final int? maxPrice;

  /// До какого времени можно назвать первую цену или заплатить без неё.
  final DateTime? openUntil;

  /// С какого времени клиент платит свою сумму, если мастер молчит.
  final DateTime? payFrom;

  /// После этого без оплаты или своей суммы новых заявок клиенту не сделать.
  final DateTime? payBy;

  /// [payBy] прошло: новые заявки уже закрыты.
  final bool isOverdue;

  /// Последняя попытка оплаты.
  final Payment? payment;
  final WorkProblem? problem;
}

class BillOffer {
  const BillOffer({
    required this.byMaster,
    required this.price,
    required this.accepted,
    required this.at,
  });

  final bool byMaster;
  final int price;

  /// Это согласие мастера на сумму клиента, а не новая цена.
  final bool accepted;
  final DateTime at;
}

/// Клиент заплатил, а с работой что-то не так. [masterWon] null, пока
/// не решено, и если деньги поделили: [isShared].
class WorkProblem {
  const WorkProblem({
    required this.reason,
    this.masterWon,
    this.isShared = false,
    this.byServer = false,
  });

  final String reason;
  final bool? masterWon;

  /// Клиенту вернули часть денег.
  final bool isShared;

  /// Клиент ничего не писал: мастер не закончил в срок, и деньги
  /// остановил сервер.
  final bool byServer;
}
