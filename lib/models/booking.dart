import 'package:latlong2/latlong.dart';

import 'avatar.dart';
import 'bill.dart';
import 'estimate.dart';
import 'move.dart';
import 'reliability.dart';
import 'review.dart';
import 'schedule.dart';
import 'travel.dart';
import 'work.dart';

export 'move.dart';

/// Что с записью.
enum BookingStatus {
  /// Мастер ещё не ответил.
  pending,

  /// Время отдали другому или закрыли, подбирают новое.
  moving,
  accepted,
  declined,
  cancelled,

  /// Мастер пришёл и назвал код клиента.
  working,
  done,
  noShow,

  /// Время прошло, и никто не отметил, что было. Закрыл сервер.
  closed,

  /// Договаривались о проезде или о новом времени, и кто-то не ответил
  /// вовремя. Закрыл сервер.
  expired;

  /// Ещё не кончилась.
  bool get isActive => switch (this) {
    pending || moving || accepted || working => true,
    _ => false,
  };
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

  /// Мастер предлагает другое время.
  propose,

  /// Клиент соглашается на одно из предложенных.
  take,

  /// Клиент сам выбирает другое время.
  choose,

  /// Клиент меняет список запасных времён.
  spare,

  /// Мастер ставит запись на запасное время клиента.
  shift,

  /// Мастер вводит код клиента.
  arrive,

  /// Работа закончена.
  finish,
  noShow('no-show'),

  /// Мастер не согласен с неявкой.
  dispute,

  /// Мастер на месте: смета или её новая версия.
  estimate,

  /// Дополнение к согласованной смете.
  extra,

  /// Клиент согласен на смету или дополнение, и деньги сразу спишутся.
  estimateAccept('estimate-accept'),
  estimateChange('estimate-change'),
  estimateDecline('estimate-decline'),

  /// Клиент принимает законченную работу: деньги уходят мастеру.
  acceptWork('accept-work'),

  /// Назвать цену работы. Клиент так возражает на цену мастера.
  workOffer('work-offer'),

  /// Мастер согласен на сумму клиента, и она сразу спишется.
  workAccept('work-accept'),

  /// Заплатить за работу: названную цену или, если её нет, свою сумму.
  workPay('work-pay'),

  /// Мастер цену не назвал, клиент вводит сумму сам. Вместе с [workPay].
  workOwn('work-own'),

  /// Клиент заплатил, а с работой что-то не так.
  workProblem('work-problem'),
  review;

  const BookingAction([this._path]);

  final String? _path;

  /// Имя на сервере и конец адреса.
  String get path => _path ?? name;
}

/// Почему запись закрылась без работы.
enum ClosedReason {
  /// Клиент отказался от сметы.
  estimateDeclined,

  /// Смету вовремя не согласовали.
  estimateExpired,

  /// Запись отменил сотрудник сервиса.
  service,
}

/// Спор о неявке. [masterWon] null, пока не решён.
class Dispute {
  const Dispute({this.masterWon});

  final bool? masterWon;
}

/// Время, которое клиент отметил удобным, кроме главного. Ничего не занимает.
class SpareTime {
  const SpareTime({
    required this.starts,
    required this.ends,
    required this.isFree,
    this.isBest = false,
  });

  final DateTime starts;
  final DateTime ends;

  /// Можно ли поставить на него запись прямо сейчас.
  final bool isFree;

  /// Свободное и ближе остальных к нынешнему времени записи.
  final bool isBest;

  /// Окно в форме: день и час начала.
  (DateTime, int) get window => (dayOf(starts), toTashkent(starts).hour);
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
    this.masterAvatar,
    required this.clientId,
    required this.clientName,
    this.clientAvatar,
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
    this.estimates,
    this.acceptance,
    this.closedReason,
    this.decline,
    this.silence,
    this.phone,
    this.windowEnds,
    this.arriveAt,
    this.rivals = 0,
    this.move,
    this.spares = const [],
    this.wantedAt,
    this.movedFrom,
  });

  /// Когда ещё удобно клиенту. Пусто, когда это уже ничего не решает.
  final List<SpareTime> spares;

  /// Какое время клиент просил сначала. null, если на нём запись и стоит.
  final DateTime? wantedAt;

  /// Когда была запись до переноса. null, если мастер её не переносил.
  final DateTime? movedFrom;

  /// Конец первого окна, если работа занимает несколько: приехать мастер
  /// обещал в первое.
  final DateTime? windowEnds;

  /// Примерно во сколько приедет мастер. null: он не уточнил.
  final DateTime? arriveAt;

  /// Сколько ещё клиентов просят это же время. Знает только мастер.
  final int rivals;

  /// Есть, пока подбирают другое время, и у закрытой, если его не нашли.
  final Move? move;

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
  final Avatar? masterAvatar;
  final int clientId;

  /// Может быть пустым: при входе по номеру имя не спрашиваем.
  final String clientName;
  final Avatar? clientAvatar;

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

  /// Смета и дополнения. null, пока мастер не пришёл и если её не было.
  final Estimates? estimates;

  /// null, пока работа не закончена или за неё не заплатили.
  final Acceptance? acceptance;

  /// null, если закрылась по другой причине или не закрылась.
  final ClosedReason? closedReason;

  /// Чем для мастера кончится отказ. null, если отказать нельзя.
  final AnswerCost? decline;

  /// Чем для мастера кончится молчание. null, если ждём не его.
  final Silence? silence;

  /// Запасные времена, которые ещё свободны.
  List<SpareTime> get freeSpares => [
    for (final spare in spares)
      if (spare.isFree) spare,
  ];

  /// Ближайшее свободное из запасных.
  SpareTime? get bestSpare =>
      spares.where((spare) => spare.isBest).firstOrNull ??
      freeSpares.firstOrNull;

  /// Цена проезда, которую назвал клиент и которая ждёт мастера.
  int? get clientPrice =>
      (travel?.offers.lastOrNull?.byMaster ?? true) ? null : travel?.openPrice;

  /// Мастер перенёс принятую запись, и клиент ещё может отказаться.
  bool isJustMoved(DateTime now) =>
      movedFrom != null &&
      status == BookingStatus.accepted &&
      now.isBefore(starts);

  /// День по Ташкенту.
  DateTime get day => dayOf(starts);

  /// Часы: «9–12».
  String get window => rangeLabel(starts, ends);

  /// Мастер ещё не ответил на заявку.
  bool get isWaiting => status == BookingStatus.pending;

  /// Заявке подбирают другое время. [starts] это то, которое хотел клиент.
  bool get isMoving => status == BookingStatus.moving;

  /// Куда ехать: точно, а пока мастер не ответил, до километра. null, если
  /// клиент не отметил место на карте или заявка закрыта.
  LatLng? get place => point ?? area;

  /// Когда мастер у клиента: само окно и время по согласованной смете,
  /// она может занять и другие дни.
  List<(DateTime, DateTime)> get visitTimes {
    final agreed = [
      for (final estimate in [?estimates?.main, ...?estimates?.extras])
        if (estimate.status == EstimateStatus.approved)
          for (final time in estimate.times) (time.starts, time.ends),
    ];
    return [
      if (!agreed.any((time) => dayOf(time.$1) == day)) (starts, ends),
      ...agreed,
    ];
  }

  /// О проезде договариваются, и сама такая заявка не закрепится.
  bool get isDeal => travel?.isNegotiable ?? false;

  /// О проезде не договорились, потому что промолчал мастер: цену он так
  /// и не назвал или не ответил на цену клиента.
  bool get isMasterSilent => switch (travel) {
    Travel(isNegotiable: true, agreed: false, :final offers) =>
      !(offers.lastOrNull?.byMaster ?? false),
    _ => false,
  };

  /// Плата за проезд, на которой уже сошлись, но которую ещё не списали.
  /// Нужна, пока подбирают время: за новое её спишут.
  int? get agreedPrice => switch (travel) {
    Travel(isNegotiable: true, agreed: true, :final price?)
        when isMoving && price > 0 =>
      price,
    _ => null,
  };

  /// Заявка ждёт моего ответа, оплаты или выбора времени. Пока время ищет
  /// мастер, клиент тоже может его выбрать, но это не обязательно.
  bool get needsAnswer =>
      isWaiting &&
          (can(BookingAction.accept) ||
              can(BookingAction.offer) ||
              can(BookingAction.pay)) ||
      isMoving &&
          (toMe
              ? can(BookingAction.propose)
              : can(BookingAction.choose) && !(move?.masterTurn ?? true));

  /// Разрешает ли сервер это действие сейчас.
  bool can(BookingAction action) => actions.contains(action);

  /// Время прошло, а что было, пока неизвестно.
  bool isPast(DateTime now) =>
      status == BookingStatus.accepted && !now.isBefore(windowEnds ?? ends);

  /// Мастер на месте, а сметы от него ещё не было и платить не за что.
  bool get isBeforeEstimate =>
      status == BookingStatus.working &&
      estimates?.main == null &&
      bill?.price == null &&
      bill?.payment == null;

  /// Закончил, а цену не назвал. Отзыв уже есть: это запись до оплаты через
  /// приложение, напоминать о ней незачем.
  bool get needsPrice =>
      toMe &&
      isDone &&
      bill?.price == null &&
      review == null &&
      can(BookingAction.workOffer);

  /// О деньгах за работу ждут меня: ответить на смету, принять работу,
  /// заплатить или назвать цену. Своя сумма клиента не в счёт: цену должен
  /// был назвать мастер.
  bool get needsMoneyAnswer {
    final isMasterTurn = estimates?.masterTurn;
    return toMe
        ? can(BookingAction.workAccept) ||
              needsPrice ||
              isMasterTurn == true ||
              isBeforeEstimate && can(BookingAction.estimate)
        : can(BookingAction.estimateAccept) && isMasterTurn == false ||
              can(BookingAction.acceptWork) ||
              can(BookingAction.workPay) && !can(BookingAction.workOwn) ||
              (estimates?.isUnfinished ?? false) &&
                  can(BookingAction.workProblem);
  }

  bool get isDone => status == BookingStatus.done;

  /// Клиент думает над сметой: мастеру пока делать нечего.
  bool get _isClientThinking => estimates?.masterTurn == false;

  /// Запись ждёт, что вошедший человек что-то отметит, ответит на смету,
  /// заплатит или, если он клиент, ответит про проезд. Новые заявки мастера отдельно: [needsAnswer].
  /// Отзыв не в счёт: он по желанию.
  bool needsMe(DateTime now) => toMe
      ? can(BookingAction.arrive) ||
            can(BookingAction.finish) && !_isClientThinking ||
            can(BookingAction.dispute) ||
            needsMoneyAnswer
      : isPast(now) || needsAnswer || needsMoneyAnswer;

  /// Стоит ли отмечать её в календаре: отменённая никого не приведёт,
  /// а у той, что в переносе, нет времени.
  bool get isVisit =>
      status != BookingStatus.moving &&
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
