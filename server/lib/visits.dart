import 'db.dart';
import 'estimates.dart';
import 'http.dart';
import 'schedule.dart';
import 'travel.dart';
import 'work_pay.dart';

/// Правила записи: кто, что и когда может с ней сделать. Здесь только
/// решения, базу меняет `booking_actions.dart`.

const sides = {'client', 'master'};

/// Что можно сделать с записью. [path] это и адрес, и имя для приложения.
enum BookingAction {
  /// Мастер принимает заявку или любая сторона цену, которую назвала другая.
  accept(sides),

  /// Назвать цену проезда или ответить своей.
  offer(sides),

  /// Списание не прошло, клиент пробует ещё раз.
  pay({'client'}),
  decline({'master'}),
  cancel({'client'}),

  /// Мастер предлагает другое время вместо занятого.
  propose({'master'}),

  /// Клиент согласен на одно из них.
  take({'client'}),

  /// Клиент выбирает другое свободное время сам.
  choose({'client'}),

  /// Клиент меняет список запасных времён.
  spare({'client'}),

  /// Мастер ставит запись на запасное время: вместо занятого или один раз
  /// переносит уже принятую.
  shift({'master'}),

  /// Мастер ввёл код клиента.
  arrive({'master'}),

  /// Работа закончена.
  finish({'master', 'client'}),
  noShow({'client'}, 'no-show'),

  /// Мастер не согласен с неявкой.
  dispute({'master'}),

  /// Мастер на месте: смета или её новая версия.
  estimate({'master'}),

  /// Дополнение к согласованной смете: ещё часы, работа или материалы.
  extra({'master'}),

  /// Клиент согласен на смету или дополнение, и деньги сразу спишутся.
  estimateAccept({'client'}, 'estimate-accept'),
  estimateChange({'client'}, 'estimate-change'),
  estimateDecline({'client'}, 'estimate-decline'),

  /// Клиент принимает законченную работу: деньги уходят мастеру.
  acceptWork({'client'}, 'accept-work'),

  /// Работа закончена без сметы. Назвать её цену. Клиент так возражает
  /// на цену мастера.
  workOffer(sides, 'work-offer'),

  /// Мастер согласен на сумму клиента.
  workAccept({'master'}, 'work-accept'),

  /// Клиент платит за работу: названную цену или, если её нет, свою сумму.
  workPay({'client'}, 'work-pay'),

  /// Мастер цену не назвал: клиент вводит сумму сам. То же, что [workPay],
  /// но есть, только когда своя сумма возможна.
  workOwn({'client'}, 'work-own'),

  /// Клиент заплатил, а с работой что-то не так.
  workProblem({'client'}, 'work-problem'),
  review({'client'});

  const BookingAction(this.actors, [this._path]);

  final Set<String> actors;
  final String? _path;

  String get path => _path ?? name;
}

/// Запись глазами одного участника и сроки из `settings`.
///
/// В [row] нужны колонки из [visitColumns] и `side`. [canPay]: подключена ли
/// оплата, без неё цену проезда не назвать.
class Visit {
  Visit(this.row, this._settings, {required this.canPay});

  final Row row;
  final Settings _settings;
  final bool canPay;

  /// Договор о проезде.
  late final deal = Deal(row, _settings);

  /// Счёт за работу.
  late final bill = Bill(row, _settings);

  /// Смета и дополнения.
  late final estimates = Estimates(row, _settings);

  DateTime? get acceptBy => row['accept_by'] as DateTime?;
  DateTime? get _acceptedAt => row['work_accepted_at'] as DateTime?;

  String get side => row['side'] as String;
  String get status => row['status'] as String;
  bool get auto => row['auto_accepted'] as bool;
  bool get hasDispute => row['has_dispute'] as bool;
  bool get hasReview => row['has_review'] as bool;
  DateTime get starts => row['starts_at'] as DateTime;
  DateTime get ends => row['ends_at'] as DateTime;

  /// Конец первого окна. Работа может занять и соседние, но приехать мастер
  /// обещал в первое: от него считаются опоздание, неявка и отмена.
  DateTime get windowEnds => starts.add(windowLength);

  /// Время занято или закрыто, подбирают другое.
  bool get isMoving => status == 'moving';

  /// Чей ответ ждём, пока подбирают время.
  String get moveTurn => row['travel_turn'] as String;
  String? get moveReason => row['move_reason'] as String?;
  int get moveRound => row['move_round'] as int;
  int get roundsLeft {
    final left = _settings['move_rounds_max'] - moveRound;
    return left < 0 ? 0 : left;
  }

  /// Варианты мастера. Свободен ли каждый ещё, добавляет `booking_times.dart`.
  late final options = (row['move_options'] as List? ?? const []).cast<Row>();

  /// Когда ещё клиенту удобно. Свободно ли, отмечает `markSpares`.
  late final spares = (row['spare_times'] as List? ?? const []).cast<Row>();
  bool get _hasFreeSpare => spares.any((spare) => spare['free'] as bool);
  bool isSpare(DateTime start) => spares.any(
    (spare) => (spare['startsAt'] as DateTime).isAtSameMomentAs(start),
  );

  /// Мастер уже переносил эту запись после того, как принял.
  bool get isShifted => row['moved_at'] != null;

  /// До какого времени принятую запись можно перенести.
  DateTime get shiftUntil =>
      starts.subtract(Duration(hours: _settings['shift_hours']));
  DateTime? get lockedUntil => row['code_locked_until'] as DateTime?;
  DateTime? get _noShowAt => row['no_show_at'] as DateTime?;

  Duration _minutes(String key) => Duration(minutes: _settings[key]);

  /// Раньше код не принимаем: приход нельзя отметить накануне.
  DateTime get arriveFrom => starts.subtract(_minutes('early_minutes'));

  /// Включительно: позже это уже опоздание.
  DateTime get onTimeUntil => windowEnds.add(_minutes('late_minutes'));
  DateTime get noShowFrom => windowEnds.add(_minutes('no_show_minutes'));
  DateTime? get disputeBy =>
      _noShowAt?.add(Duration(hours: _settings['dispute_hours']));

  /// От конца работы или от оплаты, смотря что позже. Без оплаты null.
  DateTime? get reviewBy =>
      bill.reviewFrom?.add(Duration(days: _settings['review_days']));

  /// Мастер перенёс запись сам: отказаться без последствий можно до самого
  /// начала.
  DateTime get _lateCancelFrom =>
      isShifted ? starts : starts.subtract(_minutes('late_cancel_minutes'));

  /// Отмена, из-за которой мастер уже не успеет найти другую работу.
  /// Плата за проезд тогда остаётся ему.
  bool isLateCancel(DateTime now) =>
      status == 'accepted' && !now.isBefore(_lateCancelFrom);

  /// `travel` для приложения: и договор, и что будет с деньгами.
  Row? get travel => deal.toJson(
    side,
    isPending: status == 'pending',
    refundUntil: deal.isPaid && status == 'accepted' ? _lateCancelFrom : null,
    refundAt: deal.isPaid && status == 'no_show' ? disputeBy : null,
  );

  /// Есть ли такое действие у этой стороны вообще. Клиенту отвечать нечего,
  /// если о проезде не договариваются.
  bool isMine(BookingAction action) =>
      action.actors.contains(side) &&
      (side == 'master' ||
          deal.isNegotiable ||
          !const {
            BookingAction.accept,
            BookingAction.offer,
            BookingAction.pay,
          }.contains(action));

  /// Это уже сделано: нажали дважды или повторили после обрыва связи.
  bool isRepeat(BookingAction action) => switch (action) {
    // Сошлись на цене, а оплата ещё идёт или не прошла: это тоже сделано.
    BookingAction.accept =>
      status == 'accepted' && !auto ||
          status == 'pending' && deal.agreed != null,
    BookingAction.offer =>
      status == 'pending' &&
          deal.agreed == null &&
          deal.offeredBy == side &&
          deal.turn != side,
    BookingAction.pay =>
      deal.isCharging || status == 'accepted' && (deal.agreed ?? 0) > 0,
    BookingAction.decline => status == 'declined',
    BookingAction.cancel => status == 'cancelled',
    // Повтор здесь это только те же время и варианты: смотрит `booking_actions.dart`.
    BookingAction.propose ||
    BookingAction.take ||
    BookingAction.choose ||
    BookingAction.spare ||
    BookingAction.shift => false,
    BookingAction.arrive => status == 'working',
    BookingAction.finish => status == 'done',
    BookingAction.noShow => status == 'no_show',
    BookingAction.dispute => hasDispute,
    // Свою цену мастер может исправить: повтор это только та же сумма,
    // её проверяет `booking_actions.dart`.
    BookingAction.workOffer => false,
    BookingAction.workAccept => bill.isTaken || bill.isAccepted,
    BookingAction.workPay ||
    BookingAction.workOwn => bill.isCharging || bill.isPaid,
    // Повтор здесь это та же версия: смотрит `booking_actions.dart`.
    BookingAction.estimate ||
    BookingAction.extra ||
    BookingAction.estimateAccept ||
    BookingAction.estimateChange ||
    BookingAction.estimateDecline => false,
    BookingAction.acceptWork => _acceptedAt != null,
    BookingAction.workProblem => bill.problem != null,
    BookingAction.review => hasReview,
  };

  /// Почему сейчас нельзя. null: можно.
  ApiError? refusal(BookingAction action, DateTime now) {
    const changed = ApiError(409, 'bookingChanged');
    if (!isMine(action)) return ApiError.notFound;
    switch (action) {
      case BookingAction.accept ||
          BookingAction.offer ||
          BookingAction.pay ||
          BookingAction.decline:
        if (auto) return const ApiError(409, 'answerExpired');
        if (status == 'expired') return const ApiError(409, 'requestExpired');
        // Отказать можно и пока подбирают время.
        if (isMoving && action == BookingAction.decline) return null;
        return status == 'pending' ? _dealRefusal(action) : changed;
      case BookingAction.cancel:
        if (status == 'expired') return const ApiError(409, 'requestExpired');
        if (isMoving) return null;
        if (status != 'pending' && status != 'accepted') return changed;
        if (status == 'pending' && deal.isCharging) return _paymentBusy;
        // Окно закончилось: теперь можно только сказать, как всё прошло.
        return now.isBefore(windowEnds)
            ? null
            : const ApiError(409, 'cancelClosed');
      case BookingAction.arrive:
        if (status != 'accepted') return changed;
        if (now.isBefore(arriveFrom)) return const ApiError(409, 'codeEarly');
        final locked = lockedUntil;
        return locked != null && now.isBefore(locked)
            ? ApiError(429, 'codeLocked', {'wait': _seconds(now, locked)})
            : null;
      case BookingAction.finish:
        // Не знаем, заплатил ли клиент: закончить можно через минуту.
        if (status == 'working') return bill.isCharging ? _paymentBusy : null;
        if (status != 'accepted') return changed;
        // Мастер кода не ввёл. Без него закрыть работу может только клиент
        // и только после окна: иначе опоздавший просто не вводил бы код,
        // и отзыв о нём было бы не оставить.
        if (side == 'master') return const ApiError(409, 'codeFirst');
        return now.isBefore(windowEnds)
            ? const ApiError(409, 'finishEarly')
            : null;
      case BookingAction.propose || BookingAction.take || BookingAction.choose:
        if (status == 'expired') return const ApiError(409, 'requestExpired');
        if (!isMoving) return changed;
        return switch (action) {
          // Ищет время мастер, но ждать его клиент не обязан.
          BookingAction.choose => null,
          BookingAction.take =>
            // Варианты были, но все разобрали, и очередь уже у мастера.
            moveRound == 0
                ? changed
                : options.any((option) => option['free'] as bool)
                ? null
                : const ApiError(409, 'optionTaken', {'left': 0}),
          _ when moveTurn != 'master' => const ApiError(409, 'notYourTurn'),
          _ => roundsLeft > 0 ? null : const ApiError(409, 'movesLimit'),
        };
      case BookingAction.spare:
        if (status == 'expired') return const ApiError(409, 'requestExpired');
        if (isMoving) return null;
        if (status != 'pending') return changed;
        if (deal.isCharging) return _paymentBusy;
        return deal.agreed == null ? null : changed;
      case BookingAction.shift:
        if (status == 'expired') return const ApiError(409, 'requestExpired');
        if (!isMoving) {
          // Работе назначены и другие часы: одним визитом её не перенести.
          if (status != 'accepted' || row['has_work_time'] as bool) {
            return changed;
          }
          if (isShifted) return const ApiError(409, 'shiftUsed');
          if (now.isAfter(shiftUntil)) return const ApiError(409, 'shiftLate');
        }
        return _hasFreeSpare ? null : const ApiError(409, 'spareGone');
      case BookingAction.noShow:
        if (status == 'working' || status == 'done') {
          return const ApiError(409, 'masterCame');
        }
        if (status != 'accepted') return changed;
        return now.isBefore(noShowFrom)
            ? const ApiError(409, 'noShowEarly')
            : null;
      case BookingAction.dispute:
        if (status != 'no_show' || hasDispute) return changed;
        // Деньги уже возвращаем, значит, срок вышел.
        final isRefunded = deal.payment?.startsWith('refund') ?? false;
        return isRefunded || now.isAfter(disputeBy!)
            ? const ApiError(409, 'disputeClosed')
            : null;
      case BookingAction.estimate ||
          BookingAction.extra ||
          BookingAction.estimateAccept ||
          BookingAction.estimateChange ||
          BookingAction.estimateDecline:
        return status == 'working' ? _estimateRefusal(action) : changed;
      case BookingAction.acceptWork:
        return status == 'done' && acceptBy != null && _acceptedAt == null
            ? null
            : changed;
      case BookingAction.workOffer ||
          BookingAction.workAccept ||
          BookingAction.workPay ||
          BookingAction.workOwn:
        return bill.isOpen ? _billRefusal(action, now) : changed;
      case BookingAction.workProblem:
        if (bill.isCharging) return _paymentBusy;
        if (_acceptedAt != null) return const ApiError(409, 'acceptClosed');
        return bill.payment == 'paid' ? null : changed;
      case BookingAction.review:
        if (hasReview) return const ApiError(409, 'reviewExists');
        if (status != 'done') return const ApiError(409, 'notDone');
        if (bill.payment == 'paid') return const ApiError(409, 'acceptFirst');
        final until = reviewBy;
        if (until == null) return const ApiError(409, 'reviewUnpaid');
        return now.isAfter(until) ? const ApiError(409, 'reviewClosed') : null;
    }
  }

  /// `move` для приложения: почему и как подбирают другое время. После того
  /// как заявка закрылась, остаются только причина и `silent`. [suggested]:
  /// что предложить, видит только мастер.
  Row? moveJson(List<TimeRange>? suggested) => moveReason == null
      ? null
      : {
          'reason': moveReason,
          // Мастер вовремя ничего не предложил.
          'silent': row['move_silent_at'] != null,
          'round': moveRound,
          'roundsLeft': isMoving ? roundsLeft : 0,
          'options': isMoving ? options : const <Row>[],
          'suggested': [
            if (isMoving && side == 'master' && moveTurn == 'master')
              for (final (:start, :end) in suggested ?? const <TimeRange>[])
                {'startsAt': start, 'endsAt': end},
          ],
        };

  /// `acceptance` для приложения: приняли ли работу и до какого времени ждём.
  Row? get acceptance {
    final state = switch (bill.payment) {
      'disputed' => 'problem',
      _ when row['work_accepted_by'] == 'service' => 'resolved',
      _ when _acceptedAt != null => 'accepted',
      'paid' when acceptBy != null => 'waiting',
      _ => null,
    };
    return state == null
        ? null
        : {
            'state': state,
            // Проблема срок останавливает: тогда null.
            'acceptBy': state == 'waiting' ? acceptBy : null,
            'at': _acceptedAt,
            'by': row['work_accepted_by'],
          };
  }

  /// Смета: одно обсуждают за раз, и пока идёт списание, ничего не меняем.
  ApiError? _estimateRefusal(BookingAction action) {
    const changed = ApiError(409, 'bookingChanged');
    if (bill.isCharging) return _paymentBusy;
    final open = estimates.open;
    final isLimit = estimates.versionsLeft == 0 && !estimates.isTimeLost;
    const limit = ApiError(409, 'estimatesLimit');
    switch (action) {
      case BookingAction.estimate:
        // За работу уже платят по-старому: цену назвали до этих правил.
        if (estimates.main != null || bill.price != null || bill.isTaken) {
          return changed;
        }
        if (!canPay) return _paymentOff;
        return isLimit ? limit : null;
      case BookingAction.extra:
        if (estimates.main == null || bill.problem != null) return changed;
        if (!canPay) return _paymentOff;
        if (open == null) {
          return estimates.extrasLeft > 0
              ? null
              : const ApiError(409, 'extrasLimit');
        }
        return isLimit ? limit : null;
      case BookingAction.estimateAccept:
        if (open == null) return changed;
        if (!canPay) return _paymentOff;
        return estimates.isTimeLost ? const ApiError(409, 'timeBusy') : null;
      case BookingAction.estimateChange:
        if (open?.status != 'offered') return changed;
        // Новую версию мастер уже не пришлёт.
        return isLimit ? limit : null;
      default:
        return open == null ? changed : null;
    }
  }

  /// Счёт за работу: кто и когда называет сумму, соглашается и платит.
  ApiError? _billRefusal(BookingAction action, DateTime now) {
    if (bill.isCharging) return _paymentBusy;
    if (bill.isTaken) return const ApiError(409, 'workPaid');
    if (!canPay) return _paymentOff;
    const notYourTurn = ApiError(409, 'notYourTurn');
    final by = bill.offeredBy;
    // Пока мастер на месте, цену называет смета.
    if (by == null && status == 'working') {
      return const ApiError(409, 'estimateFirst');
    }
    if (by != null && action == BookingAction.workOwn) {
      return const ApiError(409, 'bookingChanged');
    }
    if (by == null && bill.isLate(now)) {
      return const ApiError(409, 'workClosed');
    }
    switch (action) {
      case BookingAction.workOffer when side == 'master':
        // Свою цену можно и исправить, пока клиент не ответил.
        return bill.offersLeft > 0 ? null : const ApiError(409, 'offersLimit');
      case BookingAction.workOffer:
        return by == 'master' ? null : notYourTurn;
      case BookingAction.workAccept:
        return by == 'client' ? null : notYourTurn;
      default:
        // Мастер молчит слишком долго: клиент платит сумму, которую назвал.
        // Иначе мастер ушёл бы от отзыва, просто не отвечая.
        final from = bill.payFrom;
        return from != null && now.isBefore(from) ? notYourTurn : null;
    }
  }

  /// Ответ на заявку, которая ещё ждёт.
  ApiError? _dealRefusal(BookingAction action) {
    if (deal.isCharging) return _paymentBusy;
    final isAgreed = deal.agreed != null;
    if (action == BookingAction.pay) {
      if (!isAgreed) return const ApiError(409, 'bookingChanged');
      return canPay ? null : _paymentOff;
    }
    // Ждём только оплату: передумать может лишь клиент, отменив заявку.
    if (isAgreed) return const ApiError(409, 'bookingChanged');
    // Мастер может отказать, и пока клиент думает над ценой.
    if (action == BookingAction.decline) return null;
    if (action == BookingAction.offer && !deal.isNegotiable) {
      return ApiError.notFound;
    }
    if (deal.turn != side) return const ApiError(409, 'notYourTurn');
    if (action == BookingAction.offer && deal.offersLeft == 0) {
      return const ApiError(409, 'offersLimit');
    }
    final needsPayment = action == BookingAction.offer || deal.offered != null;
    return needsPayment && !canPay ? _paymentOff : null;
  }

  static const _paymentBusy = ApiError(409, 'paymentBusy');
  static const _paymentOff = ApiError(503, 'paymentUnavailable');

  /// Что участник может сделать прямо сейчас: по этому приложение
  /// показывает кнопки. На паузе после неверных кодов поле остаётся.
  List<String> actions(DateTime now) => [
    for (final action in BookingAction.values)
      if (refusal(action, now) case null || ApiError(code: 'codeLocked'))
        action.path,
  ];
}

int _seconds(DateTime now, DateTime until) =>
    (until.difference(now).inMilliseconds / 1000).ceil();

/// Колонки для [Visit]. В запросе запись называется `b`.
final visitColumns =
    '''
  $dealColumns,
  $billColumns,
  $estimateColumns,
  b.id, b.accept_by, b.work_accepted_at, b.work_accepted_by,
  b.status, b.auto_accepted, b.starts_at, b.ends_at, b.code_locked_until,
  b.moved_at, b.no_show_at, b.finished_at, b.move_reason, b.move_round, b.move_silent_at,
  (SELECT jsonb_agg(jsonb_build_object('id', o.id, 'startsAt', o.starts_at,
      'endsAt', o.ends_at, 'arriveAt', o.arrive_at) ORDER BY o.starts_at)
    FROM move_options o WHERE o.booking_id = b.id AND o.round = b.move_round)
    AS move_options,
  -- Без тех, на которые этот клиент уже записан или просится другой заявкой.
  (SELECT jsonb_agg(s.starts_at ORDER BY s.starts_at) FROM spare_times s
    WHERE s.booking_id = b.id AND NOT EXISTS (SELECT 1 FROM bookings o
      WHERE o.client_id = b.client_id AND o.master_id = b.master_id
        AND o.id <> b.id AND o.starts_at = s.starts_at
        AND o.status IN ('pending', 'accepted', 'working'))) AS spare_times,
  EXISTS (SELECT 1 FROM busy_times WHERE booking_id = b.id AND kind = 'work')
    AS has_work_time,
  EXISTS (SELECT 1 FROM disputes WHERE booking_id = b.id) AS has_dispute,
  EXISTS (SELECT 1 FROM reviews WHERE booking_id = b.id) AS has_review''';
