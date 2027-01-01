import 'package:latlong2/latlong.dart';

import '../booking.dart';
import '../estimate.dart';
import '../review.dart';
import '../travel.dart';
import '../travel_zone.dart';
import 'log_entry.dart';
import 'person.dart';
import 'staff_role.dart';

/// Что не так с заказом. Имена те же, что на сервере.
enum BookingIssue {
  /// Спор о неявке ещё не решён.
  noShow,
  workProblem,

  /// Один из двоих заблокирован, сами они уже не закончат.
  needHands,

  /// Деньги застряли в пути.
  stuckPayment;

  String get labelKey => 'staff.issue.$name';
}

/// Что сотрудник может сделать с заказом сейчас. Говорит сервер.
enum StaffAction { cancel, hold, refund, resolveNoShow, resolveWork }

/// Кто просил или решил. Имена те же, что на сервере.
enum Actor {
  client,
  master,

  /// Сервер сам, по сроку.
  system,
  staff;

  String get labelKey => 'staff.actor.$name';
}

/// Заказ в списке.
class StaffBookingRow {
  const StaffBookingRow({
    required this.id,
    required this.startsAt,
    required this.task,
    required this.client,
    required this.master,
    this.status,
    this.isOwn = false,
    this.issues = const [],
  });

  final int id;

  /// null: незнакомое, сервер новее приложения.
  final BookingStatus? status;
  final DateTime startsAt;
  final String task;
  final PersonRef client;
  final PersonRef master;

  /// Заказ самого сотрудника: решать его должен другой.
  final bool isOwn;
  final List<BookingIssue> issues;
}

/// Спор о неявке или проблема с работой в очереди.
class DisputeRow {
  const DisputeRow({
    required this.bookingId,
    required this.task,
    required this.client,
    required this.master,
    required this.openedBy,
    required this.at,
    required this.amount,
    this.reason = '',
    this.winner,
    this.isOwn = false,
  });

  final int bookingId;
  final String task;
  final PersonRef client;
  final PersonRef master;
  final Actor openedBy;
  final DateTime at;

  /// Сколько денег ждёт решения.
  final int amount;
  final String reason;
  final Winner? winner;
  final bool isOwn;
}

/// В чью пользу решили.
enum Winner {
  client,
  master,

  /// Клиенту вернули часть.
  both;

  String get labelKey => 'staff.winner.$name';
}

/// Заказ целиком, каким его видит сотрудник. Адреса и телефонов здесь нет:
/// их открывают отдельно, с причиной.
class StaffBooking {
  const StaffBooking({
    required this.id,
    required this.task,
    required this.createdAt,
    required this.startsAt,
    required this.endsAt,
    required this.client,
    required this.master,
    this.status,
    this.closedReason,
    this.photos = const [],
    this.workTitle,
    this.arrivedAt,
    this.finishedAt,
    this.acceptBy,
    this.acceptedAt,
    this.acceptedBy,
    this.wrongCodes = 0,
    this.isReliabilityCounted = true,
    this.area,
    this.events = const [],
    this.travelLevel,
    this.distanceKm,
    this.travelPrice,
    this.travelOffers = const [],
    this.workOffers = const [],
    this.estimates = const [],
    this.payments = const [],
    this.decisions = const [],
    this.dispute,
    this.workProblem,
    this.review,
    this.ratingEvents = const [],
    this.refundLeft,
    this.actions = const {},
    this.log = const [],
  });

  final int id;
  final BookingStatus? status;
  final ClosedReason? closedReason;
  final String task;

  /// Рисунки для `AppImage`.
  final List<String> photos;
  final String? workTitle;
  final DateTime createdAt;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime? arrivedAt;
  final DateTime? finishedAt;

  /// До какого времени клиент принимает работу и когда её приняли.
  final DateTime? acceptBy;
  final DateTime? acceptedAt;
  final Actor? acceptedBy;

  /// Сколько раз мастер ввёл неверный код прихода.
  final int wrongCodes;

  /// Отказ или молчание мастера идут в его надёжность.
  final bool isReliabilityCounted;

  /// Примерное место, без адреса.
  final LatLng? area;
  final PersonRef client;
  final PersonRef master;
  final List<BookingEvent> events;
  final TravelLevel? travelLevel;
  final int? distanceKm;
  final int? travelPrice;
  final List<TravelOffer> travelOffers;
  final List<StaffWorkOffer> workOffers;
  final List<StaffEstimate> estimates;
  final List<StaffPayment> payments;
  final List<StaffDecision> decisions;

  /// Решение было о плате за проезд, а не о работе. За отмену и неявку
  /// возвращают только проезд, при возврате смотрим на сам платёж.
  bool isAboutTravel(StaffDecision decision) => switch (decision.kind) {
    'noShow' || 'cancel' => true,
    'refund' => payments.any(
      (payment) => payment.id == decision.paymentId && payment.isTravel,
    ),
    _ => false,
  };
  final StaffDispute? dispute;
  final StaffWorkProblem? workProblem;
  final StaffReview? review;
  final List<StaffRatingEvent> ratingEvents;

  /// Сколько этот сотрудник ещё может вернуть по заказу. null: предела нет.
  final int? refundLeft;
  final Set<StaffAction> actions;
  final List<LogEntry> log;

  bool can(StaffAction action) => actions.contains(action);
}

/// Что и когда случилось с заказом. Событие может быть новее приложения.
typedef BookingEvent = ({String kind, Actor actor, DateTime at});

/// Сумма за работу без сметы, которую назвал один из двоих.
typedef StaffWorkOffer = ({
  bool byMaster,
  int price,
  int materials,
  bool accepted,
  DateTime at,
});

/// Версия сметы или дополнения.
class StaffEstimate {
  const StaffEstimate({
    required this.number,
    required this.version,
    required this.minutes,
    required this.labor,
    required this.materials,
    required this.at,
    this.status,
    this.hourPrice,
    this.works = const [],
    this.note = '',
    this.answer = '',
  });

  /// 0 это сама смета, дальше дополнения.
  final int number;
  final int version;
  final EstimateStatus? status;
  final int minutes;
  final int? hourPrice;
  final int labor;
  final int materials;
  final List<String> works;
  final String note;

  /// Что ответил клиент.
  final String answer;
  final DateTime at;

  int get total => labor + materials;
}

/// Одна попытка оплаты. У проезда материалов нет.
class StaffPayment {
  const StaffPayment({
    required this.id,
    required this.isTravel,
    required this.amount,
    required this.labor,
    required this.materials,
    required this.createdAt,
    this.status,
    this.returnedLabor = 0,
    this.returnedMaterials = 0,
    this.fee = 0,
    this.feeBps = 0,
    this.canRefund,
    this.isTest = false,
    this.refunds = const [],
  });

  final int id;
  final bool isTravel;
  final PaymentStatus? status;
  final int amount;
  final int labor;
  final int materials;
  final int returnedLabor;
  final int returnedMaterials;

  /// Комиссия сервиса сейчас и её ставка, сотые доли процента.
  final int fee;
  final int feeBps;

  /// Сколько ещё можно вернуть вручную. null: сейчас нельзя.
  final MoneyParts? canRefund;
  final bool isTest;
  final DateTime createdAt;

  /// Возвраты частей.
  final List<StaffRefund> refunds;

  int get returned => returnedLabor + returnedMaterials;
}

/// Деньги двумя частями: комиссию берут только с работы.
class MoneyParts {
  const MoneyParts({this.labor = 0, this.materials = 0});

  final int labor;
  final int materials;

  int get total => labor + materials;

  MoneyParts operator -(MoneyParts other) => MoneyParts(
    labor: labor - other.labor,
    materials: materials - other.materials,
  );

  /// Сколько из этого получит мастер, когда сервис возьмёт комиссию
  /// [feeBps]. Сервер считает так же, `kept_fee` в платежах.
  int payout(int feeBps) => total - (labor * feeBps / 10000).round();
}

typedef StaffRefund = ({int amount, bool isDone, DateTime at});

/// Решение сотрудника о деньгах.
class StaffDecision {
  const StaffDecision({
    required this.kind,
    required this.back,
    required this.reason,
    required this.at,
    this.paymentId,
    this.by,
  });

  /// `refund`, `noShow`, `work` или `cancel`.
  final String kind;

  /// Какой платёж вернули, только у `refund`.
  final int? paymentId;

  /// Сколько решили вернуть клиенту.
  final MoneyParts back;
  final String reason;
  final DateTime at;
  final StaffName? by;
}

/// Мастер не согласен, что не пришёл. [amount]: плата за проезд на кону.
class StaffDispute {
  const StaffDispute({
    required this.reason,
    required this.at,
    required this.amount,
    this.winner,
    this.resolvedAt,
  });

  final String reason;
  final DateTime at;
  final int amount;
  final Winner? winner;
  final DateTime? resolvedAt;
}

/// Деньги за работу остановлены. [stake]: сколько ждёт решения.
class StaffWorkProblem {
  const StaffWorkProblem({
    required this.reason,
    required this.openedBy,
    required this.at,
    required this.stake,
    this.winner,
    this.resolvedAt,
  });

  final String reason;
  final Actor openedBy;
  final DateTime at;
  final MoneyParts stake;
  final Winner? winner;
  final DateTime? resolvedAt;
}

typedef StaffReview = ({
  int stars,
  String text,
  List<ReviewTag> tags,
  List<String> photos,
  DateTime at,
  bool isHidden,
});

/// Событие, из которого складывается рейтинг мастера.
typedef StaffRatingEvent = ({int id, String kind, bool isVoided, DateTime at});

/// Адрес клиента, открытый с причиной.
typedef StaffAddress = ({String address, LatLng? point});

/// Сообщение клиента или мастера. Открыто с причиной.
class PairMessage {
  const PairMessage({
    required this.byMaster,
    required this.at,
    this.text = '',
    this.photo,
    this.isCall = false,
    this.callSeconds = 0,
  });

  final bool byMaster;
  final DateTime at;
  final String text;
  final String? photo;

  /// Звонок. [callSeconds] 0: не ответили.
  final bool isCall;
  final int callSeconds;
}
