import 'dart:math';

import 'package:postgres/postgres.dart';

import 'booking_times.dart';
import 'db.dart';
import 'deadlines.dart';
import 'estimates.dart';
import 'http.dart';
import 'moves.dart';
import 'payments.dart';
import 'reliability.dart';
import 'reviews.dart';
import 'schedule.dart';
import 'visits.dart';

/// Выполняет одно действие с записью, [action]. Можно ли оно, решает [Visit],
/// здесь меняется база. Отказ: [ApiError].
Future<void> changeBooking(
  Pool<void> db,
  Payments payments,
  int user,
  int id,
  BookingAction action,
  Map<String, dynamic> body,
  DateTime now,
) async {
  // Срок вышел секунду назад, а таймер ещё не сработал.
  await closeOverdue(db, now);
  final ApiError? refused;
  try {
    refused = await db.runTx(
      (tx) async => (await _BookingChange.load(
        tx,
        payments,
        user: user,
        id: id,
        body: body,
        now: now,
      )).apply(action),
    );
  } on ServerException catch (error) {
    throw timeError(error) ?? error;
  }
  if (refused != null) throw refused;
}

/// Одно действие с записью. Всё, что нужно для решения, прочитано под замком
/// мастера, поэтому до конца транзакции не изменится.
///
/// На каждое действие свой метод. Общие шаги, например «проверить время»
/// и «начать списание», ниже них.
class _BookingChange {
  _BookingChange._(
    this.tx,
    this.payments, {
    required this.user,
    required this.id,
    required this.master,
    required this.body,
    required this.now,
    required this.settings,
    required this.time,
    required this.visit,
  });

  /// Ставит замки и читает запись. Чужая: notFound.
  static Future<_BookingChange> load(
    TxSession tx,
    Payments payments, {
    required int user,
    required int id,
    required Map<String, dynamic> body,
    required DateTime now,
  }) async {
    final found = await tx.row(
      'SELECT master_id FROM bookings WHERE id = @id '
      'AND (client_id = @user OR master_id = @user)',
      {'id': id, 'user': user},
    );
    if (found == null) throw ApiError.notFound;
    final master = found['master_id'] as int;
    // Сначала замки, потом чтение отдельным запросом: иначе цена и платёж,
    // которые успели появиться, пока ждали, остались бы не видны.
    await lockMaster(tx, master, booking: id);
    final row = await tx.row(
      '''
        SELECT $visitColumns, b.master_id, b.arrival_code, b.code_attempts,
          CASE WHEN b.client_id = @user THEN 'client' ELSE 'master' END AS side
        FROM bookings b
        WHERE b.id = @id AND (b.client_id = @user OR b.master_id = @user)
        ''',
      {'id': id, 'user': user},
    );
    if (row == null) throw ApiError.notFound;
    final settings = await Settings.load(tx);
    // Читаем под замком: пока мы здесь, время мастера не изменится.
    final time = await MasterTime.load(tx, master, now);
    markOptions(row, time, settings, now);
    markSpares(row, id, time, settings, now);
    final visit = Visit(row, settings, canPay: payments.isOn);
    visit.estimates.addOpenTime(time, now);
    return _BookingChange._(
      tx,
      payments,
      user: user,
      id: id,
      master: master,
      body: body,
      now: now,
      settings: settings,
      time: time,
      visit: visit,
    );
  }

  final TxSession tx;
  final Payments payments;

  /// Кто нажал кнопку.
  final int user;

  /// Номер записи.
  final int id;
  final int master;
  final Map<String, dynamic> body;
  final DateTime now;
  final Settings settings;

  /// Календарь мастера, вместе с этой записью.
  final MasterTime time;
  final Visit visit;

  late final deal = visit.deal;
  late final bill = visit.bill;
  late final estimates = visit.estimates;

  /// Проверяет действие и выполняет его. Возвращает отказ, который всё равно
  /// надо сохранить: неверный код считаем.
  Future<ApiError?> apply(BookingAction action) async {
    if (!visit.isMine(action)) throw ApiError.notFound;
    if (await _isRepeat(action)) return null;
    final refusal = visit.refusal(action, now);
    if (refusal != null) throw refusal;

    switch (action) {
      case BookingAction.accept:
        await _accept();
      case BookingAction.offer:
        await _offer();
      case BookingAction.pay:
        await _pay();
      case BookingAction.propose:
        await _propose();
      case BookingAction.take:
        await _take();
      case BookingAction.choose:
        await _choose();
      case BookingAction.spare:
        await _spare();
      case BookingAction.shift:
        await _shift();
      case BookingAction.decline:
        await _decline();
      case BookingAction.cancel:
        await _cancel();
      case BookingAction.arrive:
        return _arrive();
      case BookingAction.finish:
        await _finish();
      case BookingAction.acceptWork:
        await acceptWork(tx, id, 'client', now);
      case BookingAction.estimate || BookingAction.extra:
        await _sendEstimate();
      case BookingAction.estimateAccept:
        await _acceptEstimate();
      case BookingAction.estimateChange:
        await _askEstimateChange();
      case BookingAction.estimateDecline:
        await _declineEstimate();
      case BookingAction.noShow:
        await _noShow();
      case BookingAction.dispute:
        await _dispute();
      case BookingAction.workOffer:
        await _offerWorkPrice();
      case BookingAction.workAccept:
        await _acceptWorkPrice();
      case BookingAction.workPay || BookingAction.workOwn:
        await _payWork();
      case BookingAction.workProblem:
        await openProblem(
          tx,
          id,
          reason: body.text('reason', max: 1000),
          by: 'client',
          at: now,
        );
      case BookingAction.review:
        await saveReview(tx, id, body, now);
        await _log('reviewed');
    }
    return null;
  }

  /// Это уже сделано: нажали дважды или повторили после обрыва связи.
  Future<bool> _isRepeat(BookingAction action) async {
    if (await _isEstimateRepeat(tx, visit, action, body, settings)) {
      return true;
    }
    if (action == BookingAction.workOffer &&
        !bill.isTaken &&
        bill.offeredBy == visit.side &&
        bill.price == body['price']) {
      return true;
    }
    if (_isMoveRepeat(visit, action, body)) return true;
    if (visit.isRepeat(action)) {
      // Повтор того же отзыва не ошибка, а изменить его уже нельзя.
      if (action == BookingAction.review && !await isSameReview(tx, id, body)) {
        throw const ApiError(409, 'reviewExists');
      }
      if (action == BookingAction.offer && body['price'] != deal.offered) {
        throw const ApiError(409, 'notYourTurn');
      }
      // Уже ответил, но про другое время: это не повтор.
      if (body['day'] != null && !isSameTime(visit, body)) {
        throw const ApiError(409, 'bookingChanged');
      }
      return true;
    }
    return false;
  }

  /// Мастер принимает заявку, или одна сторона соглашается на цену проезда
  /// другой. Проезд платный: сначала списание, подтвердит запись только оно.
  Future<void> _accept() async {
    final range = await _agreeTime();
    _checkTime(range);
    final price = deal.offered;
    if (price == null) {
      await _update("status = 'accepted', travel_price = @price", {
        'price': deal.isNegotiable ? 0 : null,
      });
      await _log('accepted');
      await _refresh();
      return;
    }
    // Спишем ровно то, что человек видел на экране.
    if (body['price'] != price) {
      throw ApiError(409, 'priceChanged', {'price': price});
    }
    // Подтвердит запись только успешное списание: `Payments.settle`.
    // Не пройдёт: у клиента есть время попробовать ещё раз.
    await _update(
      "travel_price = @price, turn = 'client', "
      'respond_by = @answer::timestamptz',
      {'price': price, 'answer': settings.answerBefore(range.start, now)},
    );
    await _log('travel_agreed');
    await _charge(price);
  }

  /// Назвать свою цену за проезд. Дальше отвечает вторая сторона.
  Future<void> _offer() async {
    final price = body.integer('price');
    final (min, max) = (settings['travel_min'], settings['travel_max']);
    if (price < min || price > max) {
      throw ApiError(409, 'travelPrice', {'min': min, 'max': max});
    }
    // Мастер примет, и деньги спишутся сразу: клиент должен это знать.
    if (visit.side == 'client' && body['agreeToPay'] != true) {
      throw const ApiError(409, 'agreeToPay');
    }
    final range = await _agreeTime();
    _checkTime(range);
    await tx.rows(
      'INSERT INTO travel_offers (booking_id, side, price, at) '
      'VALUES (@id, @side, @price, @now::timestamptz)',
      {'id': id, 'side': visit.side, 'price': price, 'now': now},
    );
    await _update('turn = @turn, respond_by = @answer::timestamptz', {
      'turn': visit.side == 'client' ? 'master' : 'client',
      'answer': settings.answerBefore(range.start, now),
    });
    await _log('travel_offer');
  }

  /// Клиент пробует оплатить проезд ещё раз: прошлое списание не прошло.
  Future<void> _pay() async {
    _checkTime((start: visit.starts, end: visit.ends));
    await _log('travel_retry');
    await _charge(deal.agreed!);
  }

  /// Мастер предлагает клиенту другое время, один или несколько вариантов.
  Future<void> _propose() async {
    final list = body['options'];
    final max = settings['move_options_max'];
    if (list is! List || list.isEmpty || list.length > max) {
      throw ApiError.badRequest;
    }
    final times = [
      for (final item in list)
        if (item is Map<String, dynamic>)
          readVisitTime(item, parseDay(item['day']))
        else
          throw ApiError.badRequest,
    ];
    if ({for (final option in times) option.start}.length < times.length) {
      throw ApiError.badRequest;
    }
    for (final (:start, :end, arriveAt: _) in times) {
      final range = (start: start, end: end);
      _checkTime(range);
      if (!isOpen(time, range, settings, now)) {
        throw const ApiError(409, 'slotClosed');
      }
    }
    await _update(
      "turn = 'client', move_round = move_round + 1, "
      'respond_by = @answer::timestamptz',
      {'answer': chooseBy(settings, now)},
    );
    for (final option in times) {
      await tx.rows(
        'INSERT INTO move_options '
        '(booking_id, round, starts_at, ends_at, arrive_at) VALUES (@id, '
        '@round, @start::timestamptz, @end::timestamptz, '
        '@arrive::timestamptz)',
        {
          'id': id,
          'round': visit.moveRound + 1,
          'start': option.start,
          'end': option.end,
          'arrive': option.arriveAt,
        },
      );
    }
    await _log('move_offer');
  }

  /// Клиент берёт один из вариантов мастера.
  Future<void> _take() async {
    final option = visit.options.firstWhere(
      (option) => option['id'] == body['optionId'],
      orElse: () => throw const ApiError(409, 'bookingChanged'),
    );
    if (!(option['free'] as bool)) {
      throw ApiError(409, 'optionTaken', {
        'left': visit.options.where((option) => option['free'] as bool).length,
      });
    }
    final price = deal.agreed ?? 0;
    if (price > 0) _checkPrice(price);
    final start = option['startsAt'] as DateTime;
    // Мастер это время уже подтвердил. Не сошлись в цене проезда:
    // договариваются дальше, с той же очереди.
    final isAgreed = !deal.isNegotiable || deal.agreed != null;
    await _update(
      'status = @status, starts_at = @start::timestamptz, '
      'ends_at = @end::timestamptz, arrive_at = @arrive::timestamptz, '
      'turn = @turn, respond_by = @answer::timestamptz, '
      'requested_at = @now::timestamptz, move_reason = NULL, '
      'wanted_at = NULL',
      {
        'status': isAgreed && price == 0 ? 'accepted' : 'pending',
        'start': start,
        'end': option['endsAt'],
        'arrive': option['arriveAt'],
        'turn': price > 0 ? 'client' : deal.turnByOffers,
        'answer': settings.answerBefore(start, now),
        'now': now,
      },
    );
    await dropSpare(tx, id, start);
    await _log('move_taken');
    if (price > 0) {
      await _charge(price);
    } else if (isAgreed) {
      await _log('accepted');
      await _refresh();
    }
  }

  /// Клиент сам выбирает другое свободное время. Мастер ответит заново.
  Future<void> _choose() async {
    final day = parseDay(body['day']);
    final hour = body.integer('hour');
    if (!windowHours.contains(hour)) throw ApiError.badRequest;
    final window = windowAt(day, hour);
    _checkTime(window);
    if (!isOpen(time, window, settings, now)) {
      throw const ApiError(409, 'slotClosed');
    }
    final price = deal.agreed ?? 0;
    if (price > 0) {
      _checkPrice(price);
      // О времени мастер ещё не знает, поэтому договор снова открыт:
      // клиент предлагает ту же цену, мастер её принимает.
      if (deal.offeredBy != 'client' || deal.offered != price) {
        await tx.rows(
          'INSERT INTO travel_offers (booking_id, side, price, at) '
          "VALUES (@id, 'client', @price, @now::timestamptz)",
          {'id': id, 'price': price, 'now': now},
        );
      }
    }
    await _update(
      "status = 'pending', starts_at = @start::timestamptz, "
      'ends_at = @end::timestamptz, arrive_at = NULL, turn = @turn, '
      'respond_by = @answer::timestamptz, requested_at = @now::timestamptz, '
      'move_reason = NULL, travel_price = NULL, wanted_at = NULL',
      {
        'start': window.start,
        'end': window.end,
        'turn': price > 0 ? 'master' : deal.turnByOffers,
        'answer': settings.answerBefore(window.start, now),
        'now': now,
      },
    );
    await dropSpare(tx, id, window.start);
    await _log('move_chosen');
  }

  /// Клиент меняет список времён, которые ему тоже удобны.
  Future<void> _spare() async {
    final spares = readSpares(body['times'] ?? const [], settings);
    checkSpares(spares, time, settings, now, known: visit.isSpare);
    await saveSpares(tx, id, spares, main: visit.starts);
    await _log('spare_changed');
  }

  /// Мастер ставит клиента на время, которое тот отметил запасным.
  Future<void> _shift() async {
    final range = await _agreeTime(onlySpare: true);
    if (!visit.isMoving) {
      await _update(
        'moved_at = @now::timestamptz, moved_from = @from::timestamptz',
        {'now': now, 'from': visit.starts},
      );
      await _log('shifted');
      await _refresh();
      return;
    }
    // О проезде ещё не сошлись, но клиент назвал цену сам, и мастер её
    // видит: принимает вместе с временем.
    final offered = deal.agreed == null && deal.offeredBy == 'client'
        ? deal.offered
        : null;
    if (body['price'] != null && offered != null) {
      if (body['price'] != offered) {
        throw ApiError(409, 'priceChanged', {'price': offered});
      }
      await _update('travel_price = @price', {'price': offered});
    }
    final price = deal.agreed ?? (body['price'] == null ? null : offered);
    final isAgreed = !deal.isNegotiable || price != null;
    final toPay = price ?? 0;
    if (toPay > 0 && !payments.isOn) {
      throw const ApiError(503, 'paymentUnavailable');
    }
    await _update(
      'status = @status, turn = @turn, respond_by = @answer::timestamptz, '
      'requested_at = @now::timestamptz, move_reason = NULL',
      {
        'status': isAgreed && toPay == 0 ? 'accepted' : 'pending',
        'turn': toPay > 0 ? 'client' : deal.turnByOffers,
        'answer': settings.answerBefore(range.start, now),
        'now': now,
      },
    );
    await _log('move_shifted');
    if (toPay > 0) {
      await _charge(toPay);
    } else if (isAgreed) {
      await _log('accepted');
      await _refresh();
    }
  }

  /// Мастер отказывается от заявки.
  Future<void> _decline() async {
    // Отказ может закончиться паузой. Строка мастера у нас, поэтому
    // следующая заявка её увидит.
    await _update("status = 'declined'");
    await _log('declined');
    await startPauses(tx, now, master: master);
  }

  /// Клиент отменяет запись. Поздно: плата за проезд остаётся мастеру.
  Future<void> _cancel() async {
    await _update("status = 'cancelled'");
    await _log('cancelled');
    await movePayment(
      tx,
      id,
      visit.isLateCancel(now) ? 'released' : 'refunding',
      now,
    );
    if (visit.isLateCancel(now)) {
      await tx.rows(
        'INSERT INTO client_events (client_id, booking_id, kind, at) '
        "VALUES (@user, @id, 'late_cancel', @now::timestamptz)",
        {'user': user, 'id': id, 'now': now},
      );
    } else if (visit.isShifted) {
      // Мастер принял, потом перенёс, и клиенту не подошло: это отказ
      // мастера.
      await _update('shift_refused_at = @now::timestamptz', {'now': now});
      await startPauses(tx, now, master: master);
    }
  }

  /// Мастер пришёл и ввёл код клиента. Неверный код не ошибка в базе, его
  /// надо посчитать: возвращает отказ вместо исключения.
  Future<ApiError?> _arrive() async {
    final code = body.text('code', max: 4);
    if (!RegExp(r'^\d{4}$').hasMatch(code)) throw ApiError.badRequest;
    if (code != visit.row['arrival_code']) {
      await _log('wrong_code');
      return _wrongCode(
        settings,
        attempts: visit.row['code_attempts'] as int,
        save: (attempts, lockedUntil) => _update(
          'code_attempts = @attempts, '
          'code_locked_until = @locked::timestamptz',
          {'attempts': attempts, 'locked': lockedUntil},
        ),
        now: now,
      );
    }
    await _update("status = 'working', arrived_at = @now::timestamptz", {
      'now': now,
    });
    await _log('arrived');
    await movePayment(tx, id, 'released', now);
    await _rate(now.isAfter(visit.onTimeUntil) ? 'late' : 'on_time');
    return null;
  }

  /// Работа закончена. Дальше приёмка, если она уже оплачена, или счёт.
  Future<void> _finish() async {
    await _update("status = 'done', finished_at = @now::timestamptz", {
      'now': now,
    });
    await _log('done');
    // Клиент закрыл работу без кода: значит, мастер приезжал.
    await movePayment(tx, id, 'released', now);
    final open = estimates.open;
    if (open != null && open.isMain) {
      // Смету не согласовали, а работа сделана: дальше это обычный счёт.
      await tx.rows("UPDATE estimates SET status = 'billed' WHERE id = @id", {
        'id': open.id,
      });
      await _nameWorkPrice(
        open.total,
        materials: open.materials,
        side: 'master',
      );
    } else {
      await cancelOpen(tx, id);
    }
    if (bill.payment == 'paid') {
      if (visit.side == 'client') {
        await acceptWork(tx, id, 'client', now);
      } else {
        // Мастер мог закончить сразу после оплаты: ждём не меньше, чем
        // до конца времени по смете.
        final end = estimates.endsAt;
        await _update('accept_by = @by::timestamptz', {
          'by': dayDeadline(
            end != null && end.isAfter(now) ? end : now,
            settings['accept_hours'],
            settings,
          ),
        });
      }
    }
  }

  /// Мастер отправляет смету или дополнение. Прошлая версия заменяется.
  Future<void> _sendEstimate() async {
    final draft = await readDraft(tx, visit, body, settings);
    final plan = planDraft(visit, draft, time, now);
    if (plan.missing > 0) {
      throw ApiError(409, 'timeShort', {'minutes': plan.missing});
    }
    if (!plan.isOk) {
      throw ApiError(409, 'timeBusy', {'suggested': plan.suggestedJson});
    }
    final (number, version) = (estimates.nextNumber, estimates.nextVersion);
    await tx.rows(
      "UPDATE estimates SET status = 'replaced' "
      "WHERE booking_id = @id AND status IN ('offered', 'change')",
      {'id': id},
    );
    await tx.rows(
      '''
      INSERT INTO estimates (booking_id, number, version, pricing, minutes,
        hour_price, labor, materials, works, note, chosen, at, answer_by)
      VALUES (@id, @number, @version, @pricing, @minutes, @hourPrice::int,
        @labor, @materials, @works, @note, @chosen, @now::timestamptz,
        @answer::timestamptz)
      ''',
      {
        'id': id,
        'number': number,
        'version': version,
        'pricing': draft.pricing,
        'minutes': draft.minutes,
        'hourPrice': draft.hourPrice,
        'labor': draft.labor,
        'materials': draft.materials,
        'works': textArray(draft.works),
        'note': draft.note,
        'chosen': draft.chosen == null ? null : textArray(draft.chosen!),
        'now': now,
        'answer': _answerToEstimateBy(),
      },
    );
    await _log(number == 0 ? 'estimate' : 'extra');
  }

  /// Клиент согласен со сметой: держим время и списываем деньги.
  Future<void> _acceptEstimate() async {
    final open = estimates.open!;
    // Спишем ровно то, что человек видел на экране.
    if (body['total'] != open.total) {
      throw ApiError(409, 'priceChanged', {'price': open.total});
    }
    if (body['agreeToPay'] != true) {
      throw const ApiError(409, 'agreeToPayWork');
    }
    await _log('estimate_agreed');
    // Держим время и начинаем списание одним шагом.
    await holdWork(tx, id, master, open.id, estimates.openTime!.times);
    await payments.begin(
      tx,
      id,
      open.total,
      now,
      kind: PaymentKind.work,
      materials: open.materials,
      estimate: open.id,
    );
  }

  /// Клиент просит изменить смету.
  Future<void> _askEstimateChange() async {
    await tx.rows(
      "UPDATE estimates SET status = 'change', answer = @text, "
      'answered_at = @now::timestamptz, answer_by = @answer::timestamptz '
      'WHERE id = @id',
      {
        'id': estimates.open!.id,
        'text': body.text('comment', max: 500),
        'now': now,
        'answer': _answerToEstimateBy(),
      },
    );
    await _log('estimate_change');
  }

  /// Клиент отказался от сметы или дополнения.
  Future<void> _declineEstimate() async {
    final open = estimates.open!;
    await tx.rows(
      "UPDATE estimates SET status = 'declined', answer = @text, "
      'answered_at = @now::timestamptz WHERE id = @id',
      {
        'id': open.id,
        'text': body.text('comment', max: 500, required: false),
        'now': now,
      },
    );
    await _log(open.isMain ? 'estimate_declined' : 'extra_declined');
    // Мастер приехал, но работы не будет. Дополнение: работаем по прежней.
    if (open.isMain) await closeVisit(tx, id, 'estimateDeclined');
  }

  /// Клиент говорит, что мастер не пришёл.
  Future<void> _noShow() async {
    await _update("status = 'no_show', no_show_at = @now::timestamptz", {
      'now': now,
    });
    await _log('no_show');
    await _rate('no_show');
  }

  /// Мастер не согласен с неявкой.
  Future<void> _dispute() async {
    final reason = body.text('reason', max: 1000);
    // Споры одного мастера идут по очереди: его строка у нас.
    final used = await tx.row(
      '''
        SELECT count(*)::int AS count FROM disputes d
        JOIN bookings b ON b.id = d.booking_id
        WHERE b.master_id = @id AND d.winner IS DISTINCT FROM 'master'
          AND d.created_at > @since::timestamptz
        ''',
      {
        'id': master,
        'since': now.subtract(Duration(days: settings['disputes_days'])),
      },
    );
    if (used!['count'] as int >= settings['disputes_max']) {
      throw const ApiError(409, 'tooManyDisputes');
    }
    await tx.rows(
      'INSERT INTO disputes (booking_id, reason, created_at) '
      'VALUES (@id, @reason, @now::timestamptz)',
      {'id': id, 'reason': reason, 'now': now},
    );
    await _log('disputed');
    // Срок вышел секунду назад, и деньги уже возвращаются.
    if (!await movePayment(tx, id, 'disputed', now) && deal.isPaid) {
      throw const ApiError(409, 'disputeClosed');
    }
  }

  /// Назвать сумму за работу, когда сметы не было.
  Future<void> _offerWorkPrice() async {
    final price = _workPrice();
    final materials = visit.side == 'client' || body['materials'] == null
        ? null
        : body.integer('materials', max: price);
    await _nameWorkPrice(price, materials: materials);
    await _log('work_offer');
  }

  /// Мастер согласен на сумму клиента: списываем её.
  Future<void> _acceptWorkPrice() async {
    final price = bill.price!;
    if (body['price'] != price) {
      throw ApiError(409, 'priceChanged', {'price': price});
    }
    // Клиент согласился на списание, когда называл эту сумму.
    await _nameWorkPrice(price, accepted: true);
    await _log('work_agreed');
    await payments.begin(
      tx,
      id,
      price,
      now,
      kind: PaymentKind.work,
      materials: _materialsOf(price),
    );
  }

  /// Клиент платит за работу: цену мастера или свою, если он её не назвал.
  Future<void> _payWork() async {
    final price = _workPrice();
    if (bill.price case final named? when named != price) {
      throw ApiError(409, 'priceChanged', {'price': named});
    }
    await _log('work_pay');
    await payments.begin(
      tx,
      id,
      price,
      now,
      kind: PaymentKind.work,
      materials: _materialsOf(price),
    );
  }

  /// Меняет поля этой записи.
  Future<void> _update(String set, [Map<String, Object?> values = const {}]) =>
      tx.rows('UPDATE bookings SET $set WHERE id = @id', {'id': id, ...values});

  /// Пишет событие в журнал записи от того, кто нажал.
  Future<void> _log(String kind) => logBooking(tx, id, kind, visit.side, now);

  /// Событие рейтинга. Второе такое же у одной записи не появится.
  Future<void> _rate(String kind) => tx.rows(
    'INSERT INTO rating_events (master_id, booking_id, kind, at) '
    'VALUES (@master, @id, @kind, @now::timestamptz) '
    'ON CONFLICT (booking_id, kind) DO NOTHING',
    {'master': master, 'id': id, 'kind': kind, 'now': now},
  );

  /// Сумма за работу: человек видел именно её и согласен на списание.
  int _workPrice() {
    final price = body.integer('price');
    final min = settings['work_price_min'];
    final max = settings['work_price_max'];
    if (price < min || price > max) {
      throw ApiError(409, 'workPrice', {'min': min, 'max': max});
    }
    if (visit.side == 'client' && body['agreeToPay'] != true) {
      throw const ApiError(409, 'agreeToPayWork');
    }
    return price;
  }

  /// Материалы из сметы остаются материалами, какой бы ни стала сумма.
  int _materialsOf(int price) => min(bill.materials, price);

  /// Записывает названную сумму за работу. [accepted]: это согласие на чужую.
  Future<void> _nameWorkPrice(
    int price, {
    bool accepted = false,
    int? materials,
    String? side,
  }) => tx.rows(
    'INSERT INTO work_offers (booking_id, side, price, accepted, materials, '
    'at) VALUES (@id, @side, @price, @accepted, @materials, '
    '@now::timestamptz)',
    {
      'id': id,
      'side': side ?? visit.side,
      'materials': materials ?? _materialsOf(price),
      'price': price,
      'accepted': accepted,
      'now': now,
    },
  );

  /// До какого времени ждать ответа на смету.
  DateTime _answerToEstimateBy() =>
      dayDeadline(now, settings['estimate_answer_hours'], settings);

  /// Время, которое сейчас станет занятым, ещё свободно.
  void _checkTime(TimeRange range) {
    // Своё время переносу не мешает.
    final others = time.without(id);
    if (others.isHeld(range)) throw const ApiError(409, 'slotHeld');
    if (others.isTaken(range)) throw const ApiError(409, 'slotTaken');
  }

  /// Мастер подтверждает день и часы: своё окно или несколько подряд, если
  /// работа долгая. Ничего не прислал: остаётся как было.
  ///
  /// С `day` это может быть и запасное время клиента. [onlySpare]: нужно
  /// именно оно.
  Future<TimeRange> _agreeTime({bool onlySpare = false}) async {
    if (visit.side != 'master' || body['hours'] == null) {
      if (onlySpare) throw ApiError.badRequest;
      return (start: visit.starts, end: visit.ends);
    }
    final day = body['day'];
    final chosen = readVisitTime(
      body,
      day == null ? dayOf(visit.starts) : parseDay(day),
    );
    final more = (start: chosen.start.add(windowLength), end: chosen.end);
    if (onlySpare || !chosen.start.isAtSameMomentAs(visit.starts)) {
      if (day == null) throw ApiError.badRequest;
      // Клиент мог убрать это время из списка, пока мастер думал.
      final spare = visit.spares
          .where(
            (spare) =>
                (spare['startsAt'] as DateTime).isAtSameMomentAs(chosen.start),
          )
          .firstOrNull;
      if (spare == null) throw const ApiError(409, 'spareGone');
      _checkTime((start: chosen.start, end: chosen.end));
      if (!(spare['free'] as bool)) throw const ApiError(409, 'slotClosed');
      if (!time.worksAt(more)) throw const ApiError(409, 'slotClosed');
      await swapSpare(tx, id, chosen.start);
    } else if (!time.worksAt(more)) {
      throw const ApiError(409, 'slotClosed');
    }
    await _update(
      'ends_at = @end::timestamptz, arrive_at = @arrive::timestamptz',
      {'end': chosen.end, 'arrive': chosen.arriveAt},
    );
    return (start: chosen.start, end: chosen.end);
  }

  /// Время теперь точно за этой записью: остальным подбираем другое.
  Future<void> _refresh() => refreshRequests(tx, master, settings, now);

  /// Держим время и начинаем списание одним шагом: за занятое не спишем.
  Future<void> _charge(int price) async {
    await _update('holds = true');
    await payments.begin(tx, id, price, now);
  }

  /// Клиент видел [price] и согласен, что за новое время её спишут.
  void _checkPrice(int price) {
    if (!payments.isOn) throw const ApiError(503, 'paymentUnavailable');
    if (body['price'] != price) {
      throw ApiError(409, 'priceChanged', {'price': price});
    }
    if (body['agreeToPay'] != true) throw const ApiError(409, 'agreeToPay');
  }
}

/// Читает смету из запроса. Цена за час по умолчанию из анкеты мастера.
Future<Draft> readDraft(
  Session db,
  Visit visit,
  Map<String, dynamic> body,
  Settings settings, {
  bool isPreview = false,
}) async {
  final master = await db.row('SELECT hour_price FROM masters WHERE id = @id', {
    'id': visit.row['master_id'],
  });
  return Draft.read(
    body,
    visit.estimates,
    settings,
    profilePrice: master!['hour_price'] as int?,
    isPreview: isPreview,
  );
}

/// Какое время займёт работа из [draft] и свободно ли оно.
WorkTime planDraft(Visit visit, Draft draft, MasterTime time, DateTime now) =>
    planWork(
      time,
      visit.row,
      from: visit.estimates.startFrom(now),
      minutes: draft.minutes,
      chosen: draft.chosen,
    );

/// Повторили после обрыва связи или нажали дважды: эта смета уже сохранена,
/// на эту версию уже ответили. Отвечают не на ту версию: `estimateChanged`.
Future<bool> _isEstimateRepeat(
  Session tx,
  Visit visit,
  BookingAction action,
  Map<String, dynamic> body,
  Settings settings,
) async {
  final estimates = visit.estimates;
  final open = estimates.open;
  switch (action) {
    case BookingAction.estimate || BookingAction.extra:
      return open?.status == 'offered' &&
          open!.isMain == (action == BookingAction.estimate) &&
          open.isSame(await readDraft(tx, visit, body, settings));
    case BookingAction.estimateAccept ||
        BookingAction.estimateChange ||
        BookingAction.estimateDecline:
      final id = body.integer('estimateId', min: 1);
      final answered = estimates.all.where((item) => item.id == id).firstOrNull;
      if (answered == null) throw ApiError.badRequest;
      final isCharging = visit.bill.isCharging && open?.id == id;
      final isRepeat = switch (action) {
        BookingAction.estimateAccept => answered.isApproved || isCharging,
        BookingAction.estimateChange => answered.status == 'change',
        _ => answered.status == 'declined',
      };
      if (isRepeat) return true;
      if (open != null && open.id != id) {
        throw ApiError(409, 'estimateChanged', {'estimateId': open.id});
      }
      return false;
    default:
      return false;
  }
}

/// Повторили после обрыва связи: прошлый раз уже сохранён.
bool _isMoveRepeat(
  Visit visit,
  BookingAction action,
  Map<String, dynamic> body,
) {
  bool sameWindow(Object? day, Object? hour, DateTime start) =>
      day == dayText(dayOf(start)) && hour == hourOf(start);
  switch (action) {
    case BookingAction.propose:
      final list = body['options'];
      return visit.isMoving &&
          visit.moveTurn == 'client' &&
          visit.options.isNotEmpty &&
          list is List &&
          list.length == visit.options.length &&
          list.every(
            (item) =>
                item is Map &&
                item['hours'] is List &&
                visit.options.any(
                  (option) => sameWindow(
                    item['day'],
                    (item['hours'] as List).firstOrNull,
                    option['startsAt'] as DateTime,
                  ),
                ),
          );
    case BookingAction.take:
      return (visit.status == 'accepted' || visit.status == 'pending') &&
          visit.options.any(
            (option) =>
                option['id'] == body['optionId'] &&
                (option['startsAt'] as DateTime).isAtSameMomentAs(visit.starts),
          );
    case BookingAction.choose:
      return visit.status == 'pending' &&
          sameWindow(body['day'], body['hour'], visit.starts);
    case BookingAction.shift:
      return (visit.status == 'accepted' || visit.status == 'pending') &&
          isSameTime(visit, body);
    default:
      return false;
  }
}

/// Считает неверный код. После каждых `code_attempts` подряд пауза, и каждая
/// длиннее прошлой: подобрать код, стоя не у клиента, не получится.
Future<ApiError> _wrongCode(
  Settings settings, {
  required int attempts,
  required Future<void> Function(int attempts, DateTime? lockedUntil) save,
  required DateTime now,
}) async {
  final limit = settings['code_attempts'];
  final used = attempts + 1;
  final left = (limit - used % limit) % limit;
  if (left > 0) {
    await save(used, null);
    return ApiError(409, 'wrongArrivalCode', {'left': left});
  }
  final pause = Duration(
    minutes: settings['code_pause_minutes'] * (used ~/ limit),
  );
  await save(used, now.add(pause));
  return ApiError(429, 'codeLocked', {'wait': pause.inSeconds});
}
