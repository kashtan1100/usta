import 'package:latlong2/latlong.dart';

import 'bill.dart';
import 'reliability.dart';
import 'review.dart';
import 'schedule.dart';
import 'travel.dart';
import 'work.dart';

enum BookingStatus {
  /// Мастер ещё не ответил.
  pending,
  accepted,
  declined,
  cancelled,

  /// Мастер пришёл и назвал код клиента.
  working,
  done,
  noShow,

  /// Время прошло, и никто не отметил, что было. Закрыл сервер.
  closed,

  /// Договаривались о проезде, и кто-то не ответил вовремя. Закрыл сервер.
  expired;

  /// Время мастера занято.
  bool get isActive => this == pending || this == accepted || this == working;
}

/// Что участник может сделать с записью. Можно ли сейчас, решает сервер.
/// Незнакомое действие (сервер новее приложения) пропускаем.
enum BookingAction {
  accept,

  /// Назвать цену проезда.
  offer,

  /// Списание за проезд не прошло, попробовать ещё раз.
  pay,
  decline,
  cancel,

  /// Мастер вводит код клиента.
  arrive,

  /// Работа закончена.
  finish,
  noShow('no-show'),

  /// Мастер не согласен с неявкой.
  dispute,

  /// Назвать цену работы. Клиент так возражает на цену мастера.
  workOffer('work-offer'),

  /// Мастер согласен на сумму клиента, и она сразу спишется.
  workAccept('work-accept'),

  /// Заплатить за работу: названную цену или, если её нет, свою сумму.
  workPay('work-pay'),

  /// Клиент заплатил заранее, а с работой что-то не так.
  workProblem('work-problem'),
  review;

  const BookingAction([this._path]);

  final String? _path;

  /// Имя на сервере и конец адреса.
  String get path => _path ?? name;
}

/// Спор о неявке. [masterWon] null, пока не решён.
class Dispute {
  const Dispute({required this.reason, this.masterWon});

  final String reason;
  final bool? masterWon;
}

/// Запись к мастеру, какой её видит вошедший человек.
class Booking {
  const Booking({
    required this.id,
    required this.toMe,
    required this.status,
    required this.autoAccepted,
    required this.starts,
    required this.ends,
    required this.respondBy,
    required this.task,
    required this.address,
    required this.masterId,
    required this.masterName,
    required this.clientId,
    required this.clientName,
    this.point,
    this.area,
    this.photos = const [],
    this.arrivalCode,
    this.work,
    this.actions = const {},
    this.arrivedAt,
    this.isLate,
    this.finishedAt,
    this.arriveFrom,
    this.onTimeUntil,
    this.noShowFrom,
    this.disputeBy,
    this.reviewBy,
    this.dispute,
    this.review,
    this.travel,
    this.bill,
    this.decline,
    this.silence,
    this.phone,
  });

  /// Телефон второй стороны, 9 цифр. Сервер отдаёт его, только пока запись
  /// принята или идёт, и если номер есть в аккаунте.
  final String? phone;

  final int id;

  /// true: записались ко мне, я мастер. false: записался я.
  final bool toMe;
  final BookingStatus status;

  /// Мастер не ответил вовремя, и запись подтвердилась сама.
  final bool autoAccepted;
  final DateTime starts;
  final DateTime ends;

  /// До какого времени ждём ответа, чей бы он ни был. Если о проезде уже
  /// договорились, до этого времени ждём оплату.
  final DateTime respondBy;
  final String task;

  /// Имена рисунков для `AppImage`.
  final List<String> photos;

  /// Пусто у мастера, пока он не принял заявку, и после отказа или отмены.
  final String address;

  /// Куда приехать. Видна тогда же, когда [address]. null и если клиент
  /// не отметил место на карте.
  final LatLng? point;

  /// Примерное место, до километра: для мастера, пока он не ответил.
  final LatLng? area;
  final int masterId;
  final String masterName;
  final int clientId;

  /// Может быть пустым: при входе по номеру имя не спрашиваем.
  final String clientName;

  /// Клиент называет его мастеру на месте. У мастера всегда null.
  final String? arrivalCode;

  /// Работа из каталога, если просят «так же».
  final Work? work;

  /// Что вошедший может сделать прямо сейчас.
  final Set<BookingAction> actions;

  /// Когда мастер ввёл код. null, если кода не было.
  final DateTime? arrivedAt;

  /// Опоздал ли мастер. null, если кода не было.
  final bool? isLate;
  final DateTime? finishedAt;

  /// Сроки. Есть, только пока они важны: первые три у подтверждённой записи.
  final DateTime? arriveFrom;
  final DateTime? onTimeUntil;
  final DateTime? noShowFrom;
  final DateTime? disputeBy;

  /// null и у законченной работы, пока за неё не заплатили.
  final DateTime? reviewBy;

  final Dispute? dispute;
  final Review? review;

  /// Договор о проезде. null, если зоны у мастера не было.
  final Travel? travel;

  /// Счёт за работу. null, пока мастер не пришёл.
  final Bill? bill;

  /// Чем для мастера кончится отказ. null, если отказать нельзя.
  final AnswerCost? decline;

  /// Чем для мастера кончится молчание. null, если ждём не его.
  final Silence? silence;

  DateTime get day => dayOf(starts);
  String get window => windowLabel(toTashkent(starts).hour);

  bool get isWaiting => status == BookingStatus.pending;

  /// О проезде договариваются, и сама такая заявка не закрепится.
  bool get isDeal => travel?.isNegotiable ?? false;

  /// Заявка ждёт моего ответа или оплаты.
  bool get needsAnswer =>
      isWaiting &&
      (can(BookingAction.accept) ||
          can(BookingAction.offer) ||
          can(BookingAction.pay));

  bool can(BookingAction action) => actions.contains(action);

  /// Время прошло, а что было, пока неизвестно.
  bool isPast(DateTime now) =>
      status == BookingStatus.accepted && !now.isBefore(ends);

  /// Запись ждёт, что вошедший человек что-то отметит или, если он клиент,
  /// ответит про проезд. Новые заявки мастера отдельно: [needsAnswer].
  /// Отзыв не в счёт: он по желанию.
  bool needsMe(DateTime now) => toMe
      ? can(BookingAction.arrive) ||
            can(BookingAction.finish) ||
            can(BookingAction.dispute)
      : isPast(now) || needsAnswer;

  /// Стоит ли отмечать её в календаре: отменённая никого не приведёт.
  bool get isVisit =>
      status != BookingStatus.declined &&
      status != BookingStatus.cancelled &&
      status != BookingStatus.expired;
}

/// Записи за месяц. [first] и [last]: дни самой первой и самой последней
/// записи вообще, null, если их нет.
class BookingMonth {
  const BookingMonth({required this.items, this.first, this.last});

  final List<Booking> items;
  final DateTime? first;
  final DateTime? last;
}
