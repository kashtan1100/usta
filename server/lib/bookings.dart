import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'db.dart';
import 'estimates.dart';
import 'http.dart';
import 'masters.dart';
import 'moves.dart';
import 'payments.dart';
import 'reliability.dart';
import 'reviews.dart';
import 'schedule.dart';
import 'visits.dart';
import 'work_pay.dart';
import 'zones.dart';

/// Запись к мастеру: от заявки до отзыва. Что и когда можно, решает [Visit].
///
/// Каждый адрес отвечает только участнику записи, остальным notFound.
void addBookingRoutes(
  Router router,
  Pool<void> db,
  Payments payments,
  Clock clock,
) {
  /// Свои записи с обеих сторон, поле `side` говорит, кто я в этой записи.
  router.get('/bookings', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    return json(await _loadBookings(db, payments, user, now));
  });

  /// Записи за месяц для календаря: `?side=client&month=2027-01`.
  /// `first` и `last`: до каких дней его есть смысл листать.
  router.get('/bookings/month', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    final month = parseDay('${request.url.queryParameters['month']}-01');
    await closeOverdue(db, now);
    return json(
      await _loadMonth(db, payments, user, _side(request), month, now),
    );
  });

  /// Закрытые записи, сначала новые. Дальше: `before` из прошлого ответа.
  /// `done=true`: только законченные.
  router.get('/bookings/history', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    return json(
      await _loadHistory(
        db,
        payments,
        user,
        _side(request),
        now,
        before: queryId(request, 'before'),
        onlyDone: request.url.queryParameters['done'] == 'true',
      ),
    );
  });

  router.get('/bookings/<id|[0-9]+>', (Request request, String id) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    return json(await _loadBooking(db, payments, user, _id(id), now));
  });

  /// Свободные и занятые окна мастера этой записи: для переноса. В отличие
  /// от `/masters/<id>/slots` видны и на паузе: заявка уже есть.
  router.get('/bookings/<id|[0-9]+>/slots', (Request request, String id) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    final booking = await db.row(
      'SELECT master_id FROM bookings WHERE id = @id '
      'AND (client_id = @user OR master_id = @user)',
      {'id': _id(id), 'user': user},
    );
    if (booking == null) throw ApiError.notFound;
    return json(await slotsJson(db, booking['master_id'] as int, now));
  });

  /// Черновик сметы или дополнения: считает и проверяет время, но ничего
  /// не сохраняет. Тело как у `estimate`, `works` может не быть.
  router.post('/bookings/<id|[0-9]+>/estimate-draft', (
    Request request,
    String id,
  ) async {
    final user = await requireUser(request, db);
    final now = clock();
    final body = await readJson(request);
    await closeOverdue(db, now);
    final row = await db.row(
      "SELECT $visitColumns, 'master' AS side, b.master_id "
      'FROM bookings b WHERE b.id = @id AND b.master_id = @user',
      {'id': _id(id), 'user': user},
    );
    if (row == null) throw ApiError.notFound;
    final settings = await Settings.load(db);
    final time = await MasterTime.load(db, user, now);
    final visit = Visit(row, settings, canPay: payments.isOn);
    visit.estimates.addOpenTime(time, now);
    final refusal = visit.refusal(
      visit.estimates.main == null
          ? BookingAction.estimate
          : BookingAction.extra,
      now,
    );
    if (refusal != null) throw refusal;
    final draft = await _readDraft(db, visit, body, settings, isPreview: true);
    final plan = _planDraft(visit, draft, time, now);
    final fee =
        (await db.row('SELECT service_fee(@labor::int) AS fee', {
              'labor': draft.labor,
            }))!['fee']
            as int;
    return json({
      'labor': draft.labor,
      'materials': draft.materials,
      'total': draft.total,
      'fee': fee,
      'payout': draft.total - fee,
      'hourPrice': draft.hourPrice,
      'times': timesJson(plan.times),
      'endsAt': plan.times.lastOrNull?.end,
      // false: на пути принятая запись. Подойдут окна из suggested.
      'timeOk': plan.isOk && plan.missing == 0,
      // Скольких минут не хватает в окнах, которые выбрал мастер.
      'missingMinutes': plan.missing,
      'suggested': plan.isOk ? null : plan.suggestedJson,
    });
  });

  router.post('/bookings', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    final id = await _create(db, payments, user, await readJson(request), now);
    return json(await _loadBooking(db, payments, user, id, now));
  });

  for (final action in BookingAction.values) {
    router.post('/bookings/<id|[0-9]+>/${action.path}', (
      Request request,
      String id,
    ) async {
      final user = await requireUser(request, db);
      final now = clock();
      // Остальным действиям тело не нужно.
      final body = switch (action) {
        BookingAction.arrive ||
        BookingAction.dispute ||
        BookingAction.offer ||
        BookingAction.propose ||
        BookingAction.take ||
        BookingAction.choose ||
        BookingAction.spare ||
        BookingAction.shift ||
        BookingAction.workOffer ||
        BookingAction.workAccept ||
        BookingAction.workPay ||
        BookingAction.workOwn ||
        BookingAction.workProblem ||
        BookingAction.estimate ||
        BookingAction.extra ||
        BookingAction.estimateAccept ||
        BookingAction.estimateChange ||
        BookingAction.estimateDecline ||
        BookingAction.review => await readJson(request),
        // Тело есть, если принимают цену или мастер меняет часы.
        BookingAction.accept => await readJson(request, optional: true),
        _ => const <String, dynamic>{},
      };
      await _change(db, payments, user, _id(id), action, body, now);
      // Списать или вернуть, если это действие так решило. Не вышло: запись
      // уже сохранена, и сервер попробует ещё раз сам.
      await payments.settle(db, booking: _id(id));
      return json(await _loadBooking(db, payments, user, _id(id), now));
    });
  }
}

/// Закрывает всё, у чего вышел срок. Возвращает, сколько их было.
///
/// - Мастер не ответил: время закрепляется за тем, кто просил его раньше,
///   событие `no_answer`. Остальным подбирают другое: [acceptSilent].
/// - Договаривались о проезде, и кто-то промолчал: `expired`, без событий.
/// - Не предложили или не выбрали другое время: [closeMoves].
/// - Время прошло, а что было, никто не сказал: `closed`, на рейтинг не влияет.
/// - Мастер пришёл, но ни сметы, ни конца работы нет: `done`. Если клиент уже
///   заплатил, сроки другие: [closeEstimates].
/// - Неявку никто не оспорил: плату за проезд пора вернуть.
///
/// Каждый срок это один запрос или одна транзакция: статус, журнал и событие рейтинга появляются
/// вместе. Вызывать можно сколько угодно раз и одновременно, второй раз ту же
/// запись запрос уже не найдёт. Время событий это срок, а не момент вызова:
/// сервер мог быть выключен.
///
/// Записи везде блокируем по возрастанию id, как и [lockMaster].
Future<int> closeOverdue(Pool<void> db, DateTime now) async {
  final answered = await acceptSilent(db, now);
  final moves = await closeMoves(db, now);
  final estimates = await closeEstimates(db, now);
  // Пока идёт списание, срок ответа ни при чём: согласились вовремя.
  // Но после начала окна заявка закрывается в любом случае, а деньги,
  // если их всё-таки спишут, вернёт `Payments`.
  final silent = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings b
      WHERE status = 'pending' AND travel_level IN ('outside', 'unknown')
        AND (starts_at <= @now::timestamptz
          OR respond_by <= @now::timestamptz AND NOT EXISTS (
            SELECT 1 FROM payments
            WHERE booking_id = b.id AND kind = 'travel'
              AND status = 'charging'))
      ORDER BY id FOR UPDATE
    ), late AS (
      UPDATE bookings b SET status = 'expired'
      FROM due WHERE b.id = due.id
      RETURNING b.id, b.respond_by
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'expired', 'system', respond_by FROM late
    )
    SELECT id FROM late
    ''',
    {'now': now},
  );
  final forgotten = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings
      WHERE status = 'accepted' AND ends_at + make_interval(hours =>
        (SELECT value FROM settings WHERE key = 'auto_close_hours'))
        <= @now::timestamptz
      ORDER BY id FOR UPDATE
    ), old AS (
      UPDATE bookings b SET status = 'closed'
      FROM due WHERE b.id = due.id
      RETURNING b.id, b.ends_at + make_interval(hours =>
        (SELECT value FROM settings WHERE key = 'auto_close_hours')) AS at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'auto_closed', 'system', at FROM old
    ), refund AS (
      UPDATE payments p SET status = 'refunding', tried_at = NULL
      FROM old WHERE p.booking_id = old.id AND p.kind = 'travel'
        AND p.status = 'paid'
      RETURNING old.id, old.at
    ), refund_journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'travel_refunding', 'system', at FROM refund
    )
    SELECT id FROM old
    ''',
    {'now': now},
  );
  final finished = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings b
      WHERE status = 'working' AND arrived_at + make_interval(days =>
        (SELECT value FROM settings WHERE key = 'auto_done_days'))
        <= @now::timestamptz
        AND NOT EXISTS (SELECT 1 FROM payments WHERE booking_id = b.id
          AND kind = 'work' AND status <> 'failed')
        AND NOT EXISTS (SELECT 1 FROM estimates WHERE booking_id = b.id
          AND status IN ('offered', 'change', 'approved'))
      ORDER BY id FOR UPDATE
    ), old AS (
      UPDATE bookings b SET status = 'done', finished_at = arrived_at
        + make_interval(days =>
          (SELECT value FROM settings WHERE key = 'auto_done_days'))
      FROM due WHERE b.id = due.id
      RETURNING b.id, b.finished_at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'auto_done', 'system', finished_at FROM old
    )
    SELECT id FROM old
    ''',
    {'now': now},
  );
  // Спор переводит платёж в `disputed`, поэтому сюда попадает либо он,
  // либо возврат, даже если случились одновременно.
  final missed = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT b.id, b.no_show_at FROM bookings b
      WHERE b.status = 'no_show'
        AND b.no_show_at + make_interval(hours =>
          (SELECT value FROM settings WHERE key = 'dispute_hours'))
          < @now::timestamptz
        AND EXISTS (SELECT 1 FROM payments p WHERE p.booking_id = b.id
          AND p.kind = 'travel' AND p.status = 'paid')
      ORDER BY b.id FOR UPDATE
    ), refund AS (
      UPDATE payments p SET status = 'refunding', tried_at = NULL
      FROM due b
      WHERE b.id = p.booking_id AND p.kind = 'travel' AND p.status = 'paid'
      RETURNING b.id, b.no_show_at + make_interval(hours =>
        (SELECT value FROM settings WHERE key = 'dispute_hours')) AS at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'travel_refunding', 'system', at FROM refund
    )
    SELECT id FROM refund
    ''',
    {'now': now},
  );
  return answered +
      moves +
      estimates +
      silent.length +
      forgotten.length +
      finished.length +
      missed.length;
}

/// Следит за сроками, пока сервер работает, даже если приложения закрыты.
/// Первый раз сразу: пока сервер был выключен, сроки могли пройти.
/// [onError]: не получилось, скорее всего, отключилась база.
/// Здесь же доделываются платежи и начинаются паузы мастеров.
Timer watchOverdue(
  Pool<void> db, {
  required Payments payments,
  Clock clock = DateTime.now,
  Duration every = const Duration(seconds: 10),
  Future<void> Function()? onError,
}) {
  var busy = false;
  Future<void> check() async {
    if (busy) return;
    busy = true;
    try {
      await closeOverdue(db, clock());
      await startPauses(db, clock());
      await payments.settle(db);
    } catch (error) {
      // База недоступна: попробуем в следующий раз.
      stderr.writeln('Сроки записей: $error');
      try {
        await onError?.call();
      } catch (error) {
        stderr.writeln(error);
      }
    } finally {
      busy = false;
    }
  }

  unawaited(check());
  return Timer.periodic(every, (_) => check());
}

int _id(String text) => int.tryParse(text) ?? (throw ApiError.notFound);

/// С чьей стороны смотрим: мои заявки или заявки ко мне.
String _side(Request request) {
  final side = request.url.queryParameters['side'];
  return sides.contains(side) ? side! : throw ApiError.badRequest;
}

Future<int> _create(
  Pool<void> db,
  Payments payments,
  int user,
  Map<String, dynamic> body,
  DateTime now,
) async {
  final master = body.integer('masterId', min: 1);
  final work = body['workId'] == null ? null : body.integer('workId', min: 1);
  final task = body.text('task', max: 1000);
  // Адрес места и «подъезд, квартира» вместе.
  final address = body.text('address', max: 300);
  final point = body.point();
  final photos = body.texts('photos');
  final day = parseDay(body['day']);
  final hour = body.integer('hour');
  if (!windowHours.contains(hour) || !images.containsAll(photos)) {
    throw ApiError.badRequest;
  }
  if (master == user) throw const ApiError(409, 'ownBooking');
  // Чужая просроченная заявка не должна считаться ожидающей.
  await closeOverdue(db, now);
  await startPauses(db, now, master: master);

  try {
    return await db.runTx((tx) async {
      // Две заявки одного клиента идут по очереди, иначе предел не удержать.
      await tx.rows(
        'SELECT 1 AS yes FROM users WHERE id = @id FOR NO KEY UPDATE',
        {'id': user},
      );
      // И все заявки к мастеру тоже: пока он меняет расписание, ждём.
      if (!await lockMaster(tx, master)) throw ApiError.notFound;
      // Отказ мастера берёт ту же строку: либо пауза уже видна, либо эта
      // заявка успела раньше неё.
      final paused = await pausedUntil(tx, master, now);
      if (paused != null) {
        throw ApiError(409, 'masterPaused', {'until': paused});
      }
      final settings = await Settings.load(tx);
      // Без оплаты в сервисе ни заплатить, ни возразить нельзя.
      final unpaid = payments.isOn
          ? await unpaidBill(tx, user, settings, now)
          : null;
      if (unpaid != null) {
        throw ApiError(409, 'unpaidWork', {'bookingId': unpaid});
      }
      if (work != null) {
        final own = await tx.row(
          'SELECT 1 AS yes FROM works WHERE id = @id AND master_id = @master',
          {'id': work, 'master': master},
        );
        if (own == null) throw ApiError.badRequest;
      }

      // Строка мастера занята нами, поэтому зона сейчас не сменится.
      final (:zones, :nearKm, :onlyZone) = await loadZones(tx, master);
      final travel = travelTo(point, zones, nearKm);
      final far = zoneRefusal(travel, onlyZone: onlyZone);
      if (far != null) throw far;

      final window = windowAt(day, hour);
      final own = await tx.row(
        'SELECT 1 AS yes FROM bookings WHERE client_id = @user '
        'AND master_id = @master '
        "AND status IN ('pending', 'accepted', 'working') "
        'AND starts_at < @end::timestamptz AND ends_at > @start::timestamptz',
        {
          'user': user,
          'master': master,
          'start': window.start,
          'end': window.end,
        },
      );
      if (own != null) throw const ApiError(409, 'alreadyBooked');
      // Заявки других клиентов на это же время не мешают.
      final time = await MasterTime.load(tx, master, now);
      if (time.isBusy(window)) throw const ApiError(409, 'slotTaken');
      if (!_isOpen(time, window, settings, now)) {
        throw const ApiError(409, 'slotClosed');
      }
      final spares = readSpares(body['spare'], settings);
      _checkSpares(spares, time, settings, now);
      final waiting = await tx.row(
        'SELECT count(*)::int AS count FROM bookings '
        "WHERE client_id = @id AND status IN ('pending', 'moving')",
        {'id': user},
      );
      if (waiting!['count'] as int >= settings['max_waiting']) {
        throw const ApiError(409, 'tooManyBookings');
      }

      final row = await tx.row(
        '''
        INSERT INTO bookings (client_id, master_id, work_id, task, photos,
          address, lat, lng, starts_at, ends_at, respond_by, arrival_code,
          travel_level, travel_km, travel_beyond_km, created_at, requested_at)
        VALUES (@client, @master, @work, @task, @photos, @address,
          @lat::float8, @lng::float8,
          @start::timestamptz, @end::timestamptz, @answer::timestamptz, @code,
          @level, @km, @beyondKm, @now::timestamptz, @now::timestamptz)
        RETURNING id
        ''',
        {
          'client': user,
          'master': master,
          'work': work,
          'task': task,
          'photos': textArray(photos),
          'address': address,
          'lat': point?.lat,
          'lng': point?.lng,
          'start': window.start,
          'end': window.end,
          'answer': settings.answerBefore(window.start, now),
          'level': travel?.level.name,
          'km': travel?.km,
          'beyondKm': travel?.beyondKm,
          'code': '${Random.secure().nextInt(10000)}'.padLeft(4, '0'),
          'now': now,
        },
      );
      final id = row!['id'] as int;
      await saveSpares(tx, id, spares, main: window.start);
      await logBooking(tx, id, 'created', 'client', now);
      return id;
    });
  } on ServerException catch (error) {
    throw _timeError(error) ?? error;
  }
}

/// Последнее слово о времени всегда за базой: `busy_times_no_overlap`
/// и `bookings_one_request`. null, если ошибка о другом.
ApiError? _timeError(ServerException error) => switch (error) {
  ServerException(code: '23P01') => const ApiError(409, 'slotTaken'),
  ServerException(code: '23505', constraintName: 'bookings_one_request') =>
    const ApiError(409, 'alreadyBooked'),
  _ => null,
};

/// Можно ли на это время записаться: рабочее, свободное, не слишком скоро
/// и не слишком далеко.
bool _isOpen(
  MasterTime time,
  TimeRange range,
  Settings settings,
  DateTime now,
) =>
    time.isFree(range, from: now.add(settings.lead)) &&
    !dayOf(range.start).isAfter(settings.lastDay(now));

/// Отметить запасным можно только свободное. [known] уже были в списке: их
/// могли занять потом, это не ошибка.
void _checkSpares(
  List<TimeRange> spares,
  MasterTime time,
  Settings settings,
  DateTime now, {
  bool Function(DateTime start)? known,
}) {
  for (final spare in spares) {
    if (known?.call(spare.start) ?? false) continue;
    if (!_isOpen(time, spare, settings, now)) {
      throw const ApiError(409, 'spareTaken');
    }
  }
}

Future<void> _change(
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
      (tx) => _changeIn(tx, payments, user, id, action, body, now),
    );
  } on ServerException catch (error) {
    throw _timeError(error) ?? error;
  }
  if (refused != null) throw refused;
}

/// Возвращает отказ, который всё равно надо сохранить: неверный код считаем.
Future<ApiError?> _changeIn(
  TxSession tx,
  Payments payments,
  int user,
  int id,
  BookingAction action,
  Map<String, dynamic> body,
  DateTime now,
) async {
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
  _markOptions(row, time, settings, now);
  markSpares(row, id, time, settings, now);
  final visit = Visit(row, settings, canPay: payments.isOn);
  final deal = visit.deal;
  final bill = visit.bill;
  final estimates = visit.estimates..addOpenTime(time, now);
  if (!visit.isMine(action)) throw ApiError.notFound;
  if (await _isEstimateRepeat(tx, visit, action, body, settings)) return null;
  if (action == BookingAction.workOffer &&
      !bill.isTaken &&
      bill.offeredBy == visit.side &&
      bill.price == body['price']) {
    return null;
  }
  if (_isMoveRepeat(visit, action, body)) return null;
  if (visit.isRepeat(action)) {
    // Повтор того же отзыва не ошибка, а изменить его уже нельзя.
    if (action == BookingAction.review && !await isSameReview(tx, id, body)) {
      throw const ApiError(409, 'reviewExists');
    }
    if (action == BookingAction.offer && body['price'] != deal.offered) {
      throw const ApiError(409, 'notYourTurn');
    }
    // Уже ответил, но про другое время: это не повтор.
    if (body['day'] != null && !_isSameTime(visit, body)) {
      throw const ApiError(409, 'bookingChanged');
    }
    return null;
  }
  final refusal = visit.refusal(action, now);
  if (refusal != null) throw refusal;

  Future<void> update(String set, [Map<String, Object?> values = const {}]) =>
      tx.rows('UPDATE bookings SET $set WHERE id = @id', {'id': id, ...values});
  Future<void> log(String kind) => logBooking(tx, id, kind, visit.side, now);
  Future<void> rate(String kind) => tx.rows(
    'INSERT INTO rating_events (master_id, booking_id, kind, at) '
    'VALUES (@master, @id, @kind, @now::timestamptz) '
    'ON CONFLICT (booking_id, kind) DO NOTHING',
    {'master': master, 'id': id, 'kind': kind, 'now': now},
  );

  /// Сумма за работу: человек видел именно её и согласен на списание.
  int workPrice() {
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
  int materialsOf(int price) => min(bill.materials, price);

  Future<void> nameWorkPrice(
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
      'materials': materials ?? materialsOf(price),
      'price': price,
      'accepted': accepted,
      'now': now,
    },
  );

  DateTime answerToEstimateBy() =>
      dayDeadline(now, settings['estimate_answer_hours'], settings);

  /// Время, которое сейчас станет занятым, ещё свободно.
  void checkTime(TimeRange range) {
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
  Future<TimeRange> agreeTime({bool onlySpare = false}) async {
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
      checkTime((start: chosen.start, end: chosen.end));
      if (!(spare['free'] as bool)) throw const ApiError(409, 'slotClosed');
      if (!time.worksAt(more)) throw const ApiError(409, 'slotClosed');
      await swapSpare(tx, id, chosen.start);
    } else if (!time.worksAt(more)) {
      throw const ApiError(409, 'slotClosed');
    }
    await update(
      'ends_at = @end::timestamptz, arrive_at = @arrive::timestamptz',
      {'end': chosen.end, 'arrive': chosen.arriveAt},
    );
    return (start: chosen.start, end: chosen.end);
  }

  /// Время теперь точно за этой записью: остальным подбираем другое.
  Future<void> refresh() => refreshRequests(tx, master, settings, now);

  /// Держим время и начинаем списание одним шагом: за занятое не спишем.
  Future<void> charge(int price) async {
    await update('holds = true');
    await payments.begin(tx, id, price, now);
  }

  /// Клиент видел [price] и согласен, что за новое время её спишут.
  void checkPrice(int price) {
    if (!payments.isOn) throw const ApiError(503, 'paymentUnavailable');
    if (body['price'] != price) {
      throw ApiError(409, 'priceChanged', {'price': price});
    }
    if (body['agreeToPay'] != true) throw const ApiError(409, 'agreeToPay');
  }

  switch (action) {
    case BookingAction.accept:
      final range = await agreeTime();
      checkTime(range);
      final price = deal.offered;
      if (price == null) {
        await update("status = 'accepted', travel_price = @price", {
          'price': deal.isNegotiable ? 0 : null,
        });
        await log('accepted');
        await refresh();
        break;
      }
      // Спишем ровно то, что человек видел на экране.
      if (body['price'] != price) {
        throw ApiError(409, 'priceChanged', {'price': price});
      }
      // Подтвердит запись только успешное списание: `Payments.settle`.
      // Не пройдёт: у клиента есть время попробовать ещё раз.
      await update(
        "travel_price = @price, turn = 'client', "
        'respond_by = @answer::timestamptz',
        {'price': price, 'answer': settings.answerBefore(range.start, now)},
      );
      await log('travel_agreed');
      await charge(price);
    case BookingAction.offer:
      final price = body.integer('price');
      final (min, max) = (settings['travel_min'], settings['travel_max']);
      if (price < min || price > max) {
        throw ApiError(409, 'travelPrice', {'min': min, 'max': max});
      }
      // Мастер примет, и деньги спишутся сразу: клиент должен это знать.
      if (visit.side == 'client' && body['agreeToPay'] != true) {
        throw const ApiError(409, 'agreeToPay');
      }
      final range = await agreeTime();
      checkTime(range);
      await tx.rows(
        'INSERT INTO travel_offers (booking_id, side, price, at) '
        'VALUES (@id, @side, @price, @now::timestamptz)',
        {'id': id, 'side': visit.side, 'price': price, 'now': now},
      );
      await update('turn = @turn, respond_by = @answer::timestamptz', {
        'turn': visit.side == 'client' ? 'master' : 'client',
        'answer': settings.answerBefore(range.start, now),
      });
      await log('travel_offer');
    case BookingAction.pay:
      checkTime((start: visit.starts, end: visit.ends));
      await log('travel_retry');
      await charge(deal.agreed!);
    case BookingAction.propose:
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
        checkTime(range);
        if (!_isOpen(time, range, settings, now)) {
          throw const ApiError(409, 'slotClosed');
        }
      }
      await update(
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
      await log('move_offer');
    case BookingAction.take:
      final option = visit.options.firstWhere(
        (option) => option['id'] == body['optionId'],
        orElse: () => throw const ApiError(409, 'bookingChanged'),
      );
      if (!(option['free'] as bool)) {
        throw ApiError(409, 'optionTaken', {
          'left': visit.options
              .where((option) => option['free'] as bool)
              .length,
        });
      }
      final price = deal.agreed ?? 0;
      if (price > 0) checkPrice(price);
      final start = option['startsAt'] as DateTime;
      // Мастер это время уже подтвердил. Не сошлись в цене проезда:
      // договариваются дальше, с той же очереди.
      final isAgreed = !deal.isNegotiable || deal.agreed != null;
      await update(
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
      await _dropSpare(tx, id, start);
      await log('move_taken');
      if (price > 0) {
        await charge(price);
      } else if (isAgreed) {
        await log('accepted');
        await refresh();
      }
    case BookingAction.choose:
      final day = parseDay(body['day']);
      final hour = body.integer('hour');
      if (!windowHours.contains(hour)) throw ApiError.badRequest;
      final window = windowAt(day, hour);
      checkTime(window);
      if (!_isOpen(time, window, settings, now)) {
        throw const ApiError(409, 'slotClosed');
      }
      final price = deal.agreed ?? 0;
      if (price > 0) {
        checkPrice(price);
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
      await update(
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
      await _dropSpare(tx, id, window.start);
      await log('move_chosen');
    case BookingAction.spare:
      final spares = readSpares(body['times'] ?? const [], settings);
      _checkSpares(spares, time, settings, now, known: visit.isSpare);
      await saveSpares(tx, id, spares, main: visit.starts);
      await log('spare_changed');
    case BookingAction.shift:
      final range = await agreeTime(onlySpare: true);
      if (!visit.isMoving) {
        await update(
          'moved_at = @now::timestamptz, moved_from = @from::timestamptz',
          {'now': now, 'from': visit.starts},
        );
        await log('shifted');
        await refresh();
        break;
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
        await update('travel_price = @price', {'price': offered});
      }
      final price = deal.agreed ?? (body['price'] == null ? null : offered);
      final isAgreed = !deal.isNegotiable || price != null;
      final toPay = price ?? 0;
      if (toPay > 0 && !payments.isOn) {
        throw const ApiError(503, 'paymentUnavailable');
      }
      await update(
        'status = @status, turn = @turn, respond_by = @answer::timestamptz, '
        'requested_at = @now::timestamptz, move_reason = NULL',
        {
          'status': isAgreed && toPay == 0 ? 'accepted' : 'pending',
          'turn': toPay > 0 ? 'client' : deal.turnByOffers,
          'answer': settings.answerBefore(range.start, now),
          'now': now,
        },
      );
      await log('move_shifted');
      if (toPay > 0) {
        await charge(toPay);
      } else if (isAgreed) {
        await log('accepted');
        await refresh();
      }
    case BookingAction.decline:
      // Отказ может закончиться паузой. Строка мастера у нас, поэтому
      // следующая заявка её увидит.
      await update("status = 'declined'");
      await log('declined');
      await startPauses(tx, now, master: master);
    case BookingAction.cancel:
      await update("status = 'cancelled'");
      await log('cancelled');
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
        await update('shift_refused_at = @now::timestamptz', {'now': now});
        await startPauses(tx, now, master: master);
      }
    case BookingAction.arrive:
      final code = body.text('code', max: 4);
      if (!RegExp(r'^\d{4}$').hasMatch(code)) throw ApiError.badRequest;
      if (code != row['arrival_code']) {
        await log('wrong_code');
        return _wrongCode(
          settings,
          attempts: row['code_attempts'] as int,
          save: (attempts, lockedUntil) => update(
            'code_attempts = @attempts, '
            'code_locked_until = @locked::timestamptz',
            {'attempts': attempts, 'locked': lockedUntil},
          ),
          now: now,
        );
      }
      await update("status = 'working', arrived_at = @now::timestamptz", {
        'now': now,
      });
      await log('arrived');
      await movePayment(tx, id, 'released', now);
      await rate(now.isAfter(visit.onTimeUntil) ? 'late' : 'on_time');
    case BookingAction.finish:
      await update("status = 'done', finished_at = @now::timestamptz", {
        'now': now,
      });
      await log('done');
      // Клиент закрыл работу без кода: значит, мастер приезжал.
      await movePayment(tx, id, 'released', now);
      final open = estimates.open;
      if (open != null && open.isMain) {
        // Смету не согласовали, а работа сделана: дальше это обычный счёт.
        await tx.rows("UPDATE estimates SET status = 'billed' WHERE id = @id", {
          'id': open.id,
        });
        await nameWorkPrice(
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
          await update('accept_by = @by::timestamptz', {
            'by': dayDeadline(
              end != null && end.isAfter(now) ? end : now,
              settings['accept_hours'],
              settings,
            ),
          });
        }
      }
    case BookingAction.acceptWork:
      await acceptWork(tx, id, 'client', now);
    case BookingAction.estimate || BookingAction.extra:
      final draft = await _readDraft(tx, visit, body, settings);
      final plan = _planDraft(visit, draft, time, now);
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
          'answer': answerToEstimateBy(),
        },
      );
      await log(number == 0 ? 'estimate' : 'extra');
    case BookingAction.estimateAccept:
      final open = estimates.open!;
      // Спишем ровно то, что человек видел на экране.
      if (body['total'] != open.total) {
        throw ApiError(409, 'priceChanged', {'price': open.total});
      }
      if (body['agreeToPay'] != true) {
        throw const ApiError(409, 'agreeToPayWork');
      }
      await log('estimate_agreed');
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
    case BookingAction.estimateChange:
      await tx.rows(
        "UPDATE estimates SET status = 'change', answer = @text, "
        'answered_at = @now::timestamptz, answer_by = @answer::timestamptz '
        'WHERE id = @id',
        {
          'id': estimates.open!.id,
          'text': body.text('comment', max: 500),
          'now': now,
          'answer': answerToEstimateBy(),
        },
      );
      await log('estimate_change');
    case BookingAction.estimateDecline:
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
      await log(open.isMain ? 'estimate_declined' : 'extra_declined');
      // Мастер приехал, но работы не будет. Дополнение: работаем по прежней.
      if (open.isMain) await closeVisit(tx, id, 'estimateDeclined');
    case BookingAction.noShow:
      await update("status = 'no_show', no_show_at = @now::timestamptz", {
        'now': now,
      });
      await log('no_show');
      await rate('no_show');
    case BookingAction.dispute:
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
      await log('disputed');
      // Срок вышел секунду назад, и деньги уже возвращаются.
      if (!await movePayment(tx, id, 'disputed', now) && deal.isPaid) {
        throw const ApiError(409, 'disputeClosed');
      }
    case BookingAction.workOffer:
      final price = workPrice();
      final materials = visit.side == 'client' || body['materials'] == null
          ? null
          : body.integer('materials', max: price);
      await nameWorkPrice(price, materials: materials);
      await log('work_offer');
    case BookingAction.workAccept:
      final price = bill.price!;
      if (body['price'] != price) {
        throw ApiError(409, 'priceChanged', {'price': price});
      }
      // Клиент согласился на списание, когда называл эту сумму.
      await nameWorkPrice(price, accepted: true);
      await log('work_agreed');
      await payments.begin(
        tx,
        id,
        price,
        now,
        kind: PaymentKind.work,
        materials: materialsOf(price),
      );
    case BookingAction.workPay || BookingAction.workOwn:
      final price = workPrice();
      if (bill.price case final named? when named != price) {
        throw ApiError(409, 'priceChanged', {'price': named});
      }
      await log('work_pay');
      await payments.begin(
        tx,
        id,
        price,
        now,
        kind: PaymentKind.work,
        materials: materialsOf(price),
      );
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
      await log('reviewed');
  }
  return null;
}

/// Читает смету из запроса. Цена за час по умолчанию из анкеты мастера.
Future<Draft> _readDraft(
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

WorkTime _planDraft(Visit visit, Draft draft, MasterTime time, DateTime now) =>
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
          open.isSame(await _readDraft(tx, visit, body, settings));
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

/// Отмечает, какие варианты мастера ещё свободны, и читает их время.
void _markOptions(Row row, MasterTime time, Settings settings, DateTime now) {
  row['move_options'] = [
    for (final option in (row['move_options'] as List? ?? const []).cast<Row>())
      {
        'id': option['id'],
        for (final key in ['startsAt', 'endsAt', 'arriveAt'])
          key: option[key] == null
              ? null
              : DateTime.parse(option[key] as String),
        'free': _isOpen(
          time,
          (
            start: DateTime.parse(option['startsAt'] as String),
            end: DateTime.parse(option['endsAt'] as String),
          ),
          settings,
          now,
        ),
      },
  ];
}

/// Это время стало главным: запасным ему больше не быть.
Future<void> _dropSpare(Session tx, int id, DateTime start) => tx.rows(
  'DELETE FROM spare_times WHERE booking_id = @id '
  'AND starts_at = @start::timestamptz',
  {'id': id, 'start': start},
);

/// В запросе то же окно, на котором запись стоит сейчас.
bool _isSameTime(Visit visit, Map<String, dynamic> body) =>
    body['day'] == dayText(dayOf(visit.starts)) &&
    body['hours'] is List &&
    (body['hours'] as List).firstOrNull == hourOf(visit.starts);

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
          _isSameTime(visit, body);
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

/// Код прихода отдаём только клиенту и только пока мастера ждут.
///
/// Адрес и точку мастер видит, только когда заявка за ним. Пока он не ответил,
/// есть `area`: точка, округлённая до километра. После отказа и отмены
/// не видно ничего.
final _select =
    '''
  SELECT b.id, s.side, b.auto_accepted AS "autoAccepted",
    b.starts_at AS "startsAt", b.ends_at AS "endsAt",
    b.starts_at + interval '3 hours' AS "windowEndsAt",
    b.arrive_at AS "arriveAt",
    -- Время, которое клиент просил, если мастер поставил на запасное, и время
    -- до переноса уже принятой записи.
    b.wanted_at AS "wantedAt", b.moved_from AS "movedFrom",
    b.respond_by AS "respondBy", b.created_at AS "createdAt",
    b.arrived_at AS "arrivedAt", b.finished_at AS "finishedAt",
    b.task, b.photos, b.closed_reason AS "closedReason",
    CASE WHEN s.side = 'master' THEN m.hour_price END AS master_hour_price,
    CASE WHEN s.side = 'client' OR s.is_mine THEN b.address ELSE '' END AS address,
    CASE WHEN (s.side = 'client' OR s.is_mine) AND b.lat IS NOT NULL
      THEN jsonb_build_object('lat', b.lat, 'lng', b.lng) END AS point,
    -- Сколько ещё клиентов просят то же время.
    CASE WHEN s.side = 'master' AND b.status = 'pending' THEN (
      SELECT count(*)::int FROM bookings o WHERE o.master_id = b.master_id
        AND o.status = 'pending' AND NOT o.holds AND o.id <> b.id
        AND o.starts_at = b.starts_at) ELSE 0 END AS rivals,
    CASE WHEN s.side = 'master' AND b.status IN ('pending', 'moving')
      THEN rough_point(b.lat, b.lng) END AS area,
    CASE WHEN s.side = 'client' AND b.status = 'accepted'
      THEN b.arrival_code END AS "arrivalCode",
    b.master_id AS "masterId", m.full_name AS "masterName",
    (SELECT avatar FROM users WHERE id = b.master_id) AS "masterAvatar",
    b.client_id AS "clientId", c.name AS "clientName",
    c.avatar AS "clientAvatar",
    -- Номер второй стороны, только пока договорённость в силе.
    CASE WHEN b.status IN ('accepted', 'working') THEN (
      SELECT i.display FROM identities i WHERE i.provider = 'phone'
        AND i.user_id = CASE WHEN s.side = 'client'
          THEN b.master_id ELSE b.client_id END) END AS phone,
    (SELECT $workJson FROM works WHERE id = b.work_id) AS work,
    (SELECT kind FROM rating_events WHERE booking_id = b.id
      AND kind IN ('on_time', 'late')) AS arrival,
    (SELECT jsonb_build_object('reason', reason, 'winner', winner)
      FROM disputes WHERE booking_id = b.id) AS dispute,
    (SELECT $reviewJson FROM reviews r WHERE r.booking_id = b.id) AS review,
    $visitColumns
  FROM bookings b
  JOIN masters m ON m.id = b.master_id
  JOIN users c ON c.id = b.client_id
  CROSS JOIN LATERAL (SELECT CASE WHEN b.client_id = @user::bigint
    THEN 'client' ELSE 'master' END AS side,
    b.status NOT IN ('pending', 'moving', 'declined', 'cancelled', 'expired')
      AS is_mine) s
  WHERE (b.client_id = @user::bigint OR b.master_id = @user::bigint)
''';

/// Запись для приложения: вместо служебных колонок сроки и список того,
/// что сейчас можно сделать. [answers]: чем для мастера кончится его ответ.
Row _json(
  Row row,
  Settings settings,
  DateTime now, {
  required bool canPay,
  Answers? answers,
  List<TimeRange>? suggested,
}) {
  final visit = Visit(row, settings, canPay: canPay);
  final isAccepted = visit.status == 'accepted';
  final actions = visit.actions(now);
  if (!actions.contains(BookingAction.decline.path)) answers = null;
  final decline = answers?.decline;
  return {
    for (final MapEntry(:key, :value) in row.entries)
      if (key == 'status' || !key.contains('_')) key: value,
    'actions': actions,
    // Чей ответ ждём до `respondBy`.
    'turn': visit.status == 'pending' || visit.isMoving
        ? visit.deal.turn
        : null,
    'move': visit.moveJson(suggested),
    // Когда ещё клиенту удобно, пока это что-то решает.
    'spares':
        visit.status == 'pending' ||
            visit.isMoving ||
            isAccepted && !visit.isShifted
        ? visit.spares
        : const <Row>[],
    'shiftUntil': actions.contains(BookingAction.shift.path) && isAccepted
        ? visit.shiftUntil
        : null,
    'travel': visit.travel,
    'bill': visit.bill.toJson(visit.side, now),
    'estimate': visit.estimates.toJson(
      visit.side,
      now,
      payments: visit.bill.payments,
      canStart: actions.contains(BookingAction.estimate.path),
    ),
    'acceptance': visit.acceptance,
    // Сколько баллов прибавит отказ, какой станет уровень и сколько дней
    // продлится пауза, если дойдёт до неё.
    'declineCost': decline?.cost,
    'declineLevel': decline?.level,
    'declinePauseDays': decline?.pauseDays,
    // То же про молчание, пока ждём именно мастера.
    'silence': answers == null || visit.deal.turn != 'master'
        ? null
        : {
            'result': answers.silenceResult,
            'cost': answers.silence.cost,
            'level': answers.silence.level,
            'pauseDays': answers.silence.pauseDays,
          },
    // Сроки только те, что сейчас важны, остальные null.
    'arriveFrom': isAccepted ? visit.arriveFrom : null,
    'onTimeUntil': isAccepted ? visit.onTimeUntil : null,
    'noShowFrom': isAccepted ? visit.noShowFrom : null,
    'disputeBy': visit.status == 'no_show' ? visit.disputeBy : null,
    'reviewBy': visit.status == 'done' ? visit.reviewBy : null,
  };
}

/// Пока запись такая, запасные времена что-то решают.
const _hasSpares = {'pending', 'moving', 'accepted'};

Future<List<Row>> _query(
  Session db,
  Payments payments,
  int user,
  DateTime now,
  String tail, [
  Map<String, Object?> values = const {},
]) async {
  final settings = await Settings.load(db);
  final rows = await db.rows('$_select $tail', {'user': user, ...values});
  final isAsked = rows.any(
    (row) =>
        row['side'] == 'master' &&
        const {'pending', 'moving'}.contains(row['status']),
  );
  final times = await MasterTime.loadAll(db, {
    for (final row in rows)
      if (row['status'] == 'moving' ||
          row['status'] == 'working' && row['work_estimates'] != null ||
          row['spare_times'] != null && _hasSpares.contains(row['status']))
        row['masterId'] as int,
  }, now);
  for (final row in rows) {
    final time = times[row['masterId']];
    if (!_hasSpares.contains(row['status'])) row['spare_times'] = null;
    if (time == null) continue;
    _markOptions(row, time, settings, now);
    markSpares(row, row['id'] as int, time, settings, now);
    Estimates(row, settings).addOpenTime(time, now);
  }
  // Мастер здесь всегда вошедший: чужие варианты не нужны.
  final suggested = times.containsKey(user)
      ? await suggestTimes(db, user, times[user]!, settings, now)
      : const <int, List<TimeRange>>{};
  final answers = isAsked
      ? await answerResults(db, user, now)
      : const <int, Answers>{};
  return [
    for (final row in rows)
      _json(
        row,
        settings,
        now,
        canPay: payments.isOn,
        answers: answers[row['id']],
        suggested: suggested[row['id']],
      ),
  ];
}

Future<Row> _loadBooking(
  Session db,
  Payments payments,
  int user,
  int id,
  DateTime now,
) async =>
    (await _query(db, payments, user, now, 'AND b.id = @id', {
      'id': id,
    })).firstOrNull ??
    (throw ApiError.notFound);

const _open = "('pending', 'moving', 'accepted', 'working')";

/// Все действующие записи и последние закрытые за месяц, по 20 с каждой
/// стороны: иначе заявки к мастеру вытеснили бы его собственные.
Future<List<Row>> _loadBookings(
  Session db,
  Payments payments,
  int user,
  DateTime now,
) async => [
  ...await _query(
    db,
    payments,
    user,
    now,
    'AND b.status IN $_open ORDER BY b.starts_at, b.id',
  ),
  for (final side in sides)
    ...await _query(
      db,
      payments,
      user,
      now,
      'AND b.${side}_id = @user::bigint AND b.status NOT IN $_open '
      'AND b.starts_at > @since::timestamptz '
      'ORDER BY b.starts_at DESC, b.id DESC LIMIT 20',
      {'since': now.subtract(const Duration(days: 30))},
    ),
];

/// Время по согласованной смете, `t`.
const _workTimes =
    "LEFT JOIN estimates e ON e.booking_id = b.id AND e.status = 'approved' "
    'LEFT JOIN estimate_times t ON t.estimate_id = e.id';

Future<Row> _loadMonth(
  Session db,
  Payments payments,
  int user,
  String side,
  DateTime month,
  DateTime now,
) async {
  final edges = await db.row(
    'SELECT min(b.starts_at) AS first, '
    'greatest(max(b.starts_at), max(t.starts_at)) AS last '
    'FROM bookings b $_workTimes WHERE b.${side}_id = @user',
    {'user': user},
  );
  final first = edges!['first'] as DateTime?;
  final last = edges['last'] as DateTime?;
  return {
    'first': first == null ? null : dayText(dayOf(first)),
    'last': last == null ? null : dayText(dayOf(last)),
    'items': await _query(
      db,
      payments,
      user,
      now,
      'AND b.${side}_id = @user::bigint '
      // Работа по смете могла перейти на следующий месяц.
      'AND (b.starts_at >= @from::timestamptz AND b.starts_at < @to::timestamptz '
      'OR b.id IN (SELECT b.id FROM bookings b $_workTimes '
      'WHERE b.${side}_id = @user::bigint AND t.starts_at < @to::timestamptz '
      'AND t.ends_at > @from::timestamptz)) '
      'ORDER BY b.starts_at, b.id',
      {
        'from': timeAt(month, 0),
        'to': timeAt(DateTime.utc(month.year, month.month + 1), 0),
      },
    ),
  };
}

Future<Row> _loadHistory(
  Session db,
  Payments payments,
  int user,
  String side,
  DateTime now, {
  required int? before,
  required bool onlyDone,
}) async {
  final status = onlyDone ? "b.status = 'done'" : 'b.status NOT IN $_open';
  return page(
    await _query(
      db,
      payments,
      user,
      now,
      'AND b.${side}_id = @user::bigint AND $status '
      'AND (@before::bigint IS NULL OR (b.starts_at, b.id) < '
      '(SELECT starts_at, id FROM bookings WHERE id = @before::bigint)) '
      'ORDER BY b.starts_at DESC, b.id DESC LIMIT ${pageSize + 1}',
      {'before': before},
    ),
    (row) => row['id'] as int,
  );
}
