import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'db.dart';
import 'http.dart';
import 'masters.dart';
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
        BookingAction.workOffer ||
        BookingAction.workAccept ||
        BookingAction.workPay ||
        BookingAction.workProblem ||
        BookingAction.review => await readJson(request),
        // Тело есть, только если принимают цену.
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
/// - Мастер не ответил: заявка закрепляется за ним, событие `no_answer`.
/// - Договаривались о проезде, и кто-то промолчал: `expired`, без событий.
/// - Время прошло, а что было, никто не сказал: `closed`, на рейтинг не влияет.
/// - Мастер пришёл, но работу никто не закрыл: `done`, и деньги за работу,
///   если клиент заплатил заранее, теперь мастера.
/// - Неявку никто не оспорил: плату за проезд пора вернуть.
///
/// Каждый срок это один запрос: статус, журнал и событие рейтинга появляются
/// вместе. Вызывать можно сколько угодно раз и одновременно, второй раз ту же
/// запись запрос уже не найдёт. Время событий это срок, а не момент вызова:
/// сервер мог быть выключен.
Future<int> closeOverdue(Session db, DateTime now) async {
  final answered = await db.rows(
    '''
    WITH late AS (
      UPDATE bookings SET status = 'accepted', auto_accepted = true
      WHERE status = 'pending' AND respond_by <= @now::timestamptz
        AND coalesce(travel_level, 'inside') IN ('inside', 'near')
      RETURNING id, master_id, respond_by
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'auto_accepted', 'system', respond_by FROM late
    ), rating AS (
      INSERT INTO rating_events (master_id, booking_id, kind, at)
      SELECT master_id, id, 'no_answer', respond_by FROM late
      ON CONFLICT (booking_id, kind) DO NOTHING
    )
    SELECT id FROM late
    ''',
    {'now': now},
  );
  // Пока идёт списание, срок ответа ни при чём: согласились вовремя.
  // Но после начала окна заявка закрывается в любом случае, а деньги,
  // если их всё-таки спишут, вернёт `Payments`.
  final silent = await db.rows(
    '''
    WITH late AS (
      UPDATE bookings b SET status = 'expired'
      WHERE status = 'pending' AND travel_level IN ('outside', 'unknown')
        AND (starts_at <= @now::timestamptz
          OR respond_by <= @now::timestamptz AND NOT EXISTS (
            SELECT 1 FROM payments
            WHERE booking_id = b.id AND kind = 'travel'
              AND status = 'charging'))
      RETURNING id, respond_by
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
    WITH old AS (
      UPDATE bookings SET status = 'closed'
      WHERE status = 'accepted' AND ends_at + make_interval(hours =>
        (SELECT value FROM settings WHERE key = 'auto_close_hours'))
        <= @now::timestamptz
      RETURNING id, ends_at + make_interval(hours =>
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
    WITH old AS (
      UPDATE bookings SET status = 'done', finished_at = arrived_at
        + make_interval(days =>
          (SELECT value FROM settings WHERE key = 'auto_done_days'))
      WHERE status = 'working' AND arrived_at + make_interval(days =>
        (SELECT value FROM settings WHERE key = 'auto_done_days'))
        <= @now::timestamptz
      RETURNING id, finished_at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'auto_done', 'system', finished_at FROM old
    ), release AS (
      UPDATE payments p SET status = 'released', tried_at = NULL,
        settled_at = old.finished_at
      FROM old WHERE p.booking_id = old.id AND p.kind = 'work'
        AND p.status = 'paid'
      RETURNING old.id, old.finished_at
    ), release_journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'work_released', 'system', finished_at FROM release
    )
    SELECT id FROM old
    ''',
    {'now': now},
  );
  // Спор переводит платёж в `disputed`, поэтому сюда попадает либо он,
  // либо возврат, даже если случились одновременно.
  final missed = await db.rows(
    '''
    WITH refund AS (
      UPDATE payments p SET status = 'refunding', tried_at = NULL
      FROM bookings b
      WHERE b.id = p.booking_id AND p.kind = 'travel' AND p.status = 'paid'
        AND b.status = 'no_show'
        AND b.no_show_at + make_interval(hours =>
          (SELECT value FROM settings WHERE key = 'dispute_hours'))
          < @now::timestamptz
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
  return answered.length +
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
      final found = await tx.row(
        'SELECT 1 AS yes FROM masters WHERE id = @id FOR NO KEY UPDATE',
        {'id': master},
      );
      if (found == null) throw ApiError.notFound;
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

      final start = timeAt(day, hour);
      final end = start.add(windowLength);
      final taken = await tx.row(
        'SELECT client_id FROM bookings WHERE master_id = @master '
        "AND status IN ('pending', 'accepted', 'working') "
        'AND starts_at < @end::timestamptz AND ends_at > @start::timestamptz',
        {'master': master, 'start': start, 'end': end},
      );
      if (taken != null) {
        throw ApiError(
          409,
          taken['client_id'] == user ? 'alreadyBooked' : 'slotTaken',
        );
      }
      final free = await freeWindows(
        tx,
        [master],
        settings: settings,
        now: now,
        lastDay: settings.lastDay(now),
      );
      if (!(free[master]![day]?.contains(hour) ?? false)) {
        throw const ApiError(409, 'slotClosed');
      }
      final waiting = await tx.row(
        'SELECT count(*)::int AS count FROM bookings '
        "WHERE client_id = @id AND status = 'pending'",
        {'id': user},
      );
      if (waiting!['count'] as int >= settings['max_waiting']) {
        throw const ApiError(409, 'tooManyBookings');
      }

      final row = await tx.row(
        '''
        INSERT INTO bookings (client_id, master_id, work_id, task, photos,
          address, lat, lng, starts_at, ends_at, respond_by, arrival_code,
          travel_level, travel_km, travel_beyond_km, created_at)
        VALUES (@client, @master, @work, @task, @photos, @address,
          @lat::float8, @lng::float8,
          @start::timestamptz, @end::timestamptz, @answer::timestamptz, @code,
          @level, @km, @beyondKm, @now::timestamptz)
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
          'start': start,
          'end': end,
          'answer': settings.answerBefore(start, now),
          'level': travel?.level.name,
          'km': travel?.km,
          'beyondKm': travel?.beyondKm,
          'code': '${Random.secure().nextInt(10000)}'.padLeft(4, '0'),
          'now': now,
        },
      );
      final id = row!['id'] as int;
      await logBooking(tx, id, 'created', 'client', now);
      return id;
    });
  } on ServerException catch (error) {
    // Последнее слово за ограничением базы `bookings_no_overlap`.
    if (error.code == '23P01') throw const ApiError(409, 'slotTaken');
    rethrow;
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
  // Отказ, который всё равно надо сохранить: неверный код считаем.
  final refused = await db.runTx<ApiError?>((tx) async {
    // Сначала замок, потом чтение отдельным запросом: иначе цена и платёж,
    // которые успели появиться, пока ждали, остались бы не видны.
    await tx.rows('SELECT 1 AS yes FROM bookings WHERE id = @id FOR UPDATE', {
      'id': id,
    });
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
    final visit = Visit(row, settings, canPay: payments.isOn);
    final deal = visit.deal;
    final bill = visit.bill;
    if (!visit.isMine(action)) throw ApiError.notFound;
    if (action == BookingAction.workOffer &&
        !bill.isTaken &&
        bill.offeredBy == visit.side &&
        bill.price == body['price']) {
      return null;
    }
    if (visit.isRepeat(action)) {
      // Повтор того же отзыва не ошибка, а изменить его уже нельзя.
      if (action == BookingAction.review && !await isSameReview(tx, id, body)) {
        throw const ApiError(409, 'reviewExists');
      }
      if (action == BookingAction.offer && body['price'] != deal.offered) {
        throw const ApiError(409, 'notYourTurn');
      }
      return null;
    }
    final refusal = visit.refusal(action, now);
    if (refusal != null) throw refusal;

    final master = row['master_id'] as int;
    Future<void> update(String set, [Map<String, Object?> values = const {}]) =>
        tx.rows('UPDATE bookings SET $set WHERE id = @id', {
          'id': id,
          ...values,
        });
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

    Future<void> nameWorkPrice(int price, {bool accepted = false}) => tx.rows(
      'INSERT INTO work_offers (booking_id, side, price, accepted, at) '
      'VALUES (@id, @side, @price, @accepted, @now::timestamptz)',
      {
        'id': id,
        'side': visit.side,
        'price': price,
        'accepted': accepted,
        'now': now,
      },
    );

    /// Строка мастера, как у новой заявки к нему: они идут по очереди.
    Future<void> lockMaster() => tx.rows(
      'SELECT 1 AS yes FROM masters WHERE id = @id FOR NO KEY UPDATE',
      {'id': master},
    );

    switch (action) {
      case BookingAction.accept:
        final price = deal.offered;
        if (price == null) {
          await update("status = 'accepted', travel_price = @price", {
            'price': deal.isNegotiable ? 0 : null,
          });
          await log('accepted');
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
          {'price': price, 'answer': settings.answerBefore(visit.starts, now)},
        );
        await log('travel_agreed');
        await payments.begin(tx, id, price, now);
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
        await tx.rows(
          'INSERT INTO travel_offers (booking_id, side, price, at) '
          'VALUES (@id, @side, @price, @now::timestamptz)',
          {'id': id, 'side': visit.side, 'price': price, 'now': now},
        );
        await update('turn = @turn, respond_by = @answer::timestamptz', {
          'turn': visit.side == 'client' ? 'master' : 'client',
          'answer': settings.answerBefore(visit.starts, now),
        });
        await log('travel_offer');
      case BookingAction.pay:
        await log('travel_retry');
        await payments.begin(tx, id, deal.agreed!, now);
      case BookingAction.decline:
        // Отказ может закончиться паузой, и следующая заявка должна её увидеть.
        await lockMaster();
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
        for (final kind in PaymentKind.values) {
          await movePayment(tx, id, 'released', now, kind: kind);
        }
      case BookingAction.noShow:
        await update("status = 'no_show', no_show_at = @now::timestamptz", {
          'now': now,
        });
        await log('no_show');
        await rate('no_show');
      case BookingAction.dispute:
        final reason = body.text('reason', max: 1000);
        // Споры одного мастера идут по очереди, иначе предел не удержать.
        await lockMaster();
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
        await nameWorkPrice(workPrice());
        await log('work_offer');
      case BookingAction.workAccept:
        final price = bill.price!;
        if (body['price'] != price) {
          throw ApiError(409, 'priceChanged', {'price': price});
        }
        // Клиент согласился на списание, когда называл эту сумму.
        await nameWorkPrice(price, accepted: true);
        await log('work_agreed');
        await payments.begin(tx, id, price, now, kind: PaymentKind.work);
      case BookingAction.workPay:
        final price = workPrice();
        if (bill.price case final named? when named != price) {
          throw ApiError(409, 'priceChanged', {'price': named});
        }
        await log('work_pay');
        await payments.begin(tx, id, price, now, kind: PaymentKind.work);
      case BookingAction.workProblem:
        await tx.rows(
          'INSERT INTO work_problems (booking_id, reason, created_at) '
          'VALUES (@id, @reason, @now::timestamptz)',
          {'id': id, 'reason': body.text('reason', max: 1000), 'now': now},
        );
        await log('work_problem');
        await movePayment(tx, id, 'disputed', now, kind: PaymentKind.work);
      case BookingAction.review:
        await saveReview(tx, id, body, now);
        await log('reviewed');
    }
    return null;
  });
  if (refused != null) throw refused;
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
    b.respond_by AS "respondBy", b.created_at AS "createdAt",
    b.arrived_at AS "arrivedAt", b.finished_at AS "finishedAt",
    b.task, b.photos,
    CASE WHEN s.side = 'client' OR s.is_mine THEN b.address ELSE '' END AS address,
    CASE WHEN (s.side = 'client' OR s.is_mine) AND b.lat IS NOT NULL
      THEN jsonb_build_object('lat', b.lat, 'lng', b.lng) END AS point,
    CASE WHEN s.side = 'master' AND b.status = 'pending'
      THEN rough_point(b.lat, b.lng) END AS area,
    CASE WHEN s.side = 'client' AND b.status = 'accepted'
      THEN b.arrival_code END AS "arrivalCode",
    b.master_id AS "masterId", m.full_name AS "masterName",
    b.client_id AS "clientId", c.name AS "clientName",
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
    b.status NOT IN ('pending', 'declined', 'cancelled', 'expired')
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
    'turn': visit.status == 'pending' ? visit.deal.turn : null,
    'travel': visit.travel,
    'bill': visit.bill.toJson(visit.side, now),
    // Сколько баллов прибавит отказ, какой станет уровень и сколько дней
    // продлится пауза, если дойдёт до неё.
    'declineCost': decline?.cost,
    'declineLevel': decline?.level,
    'declinePauseDays': decline?.pauseDays,
    // То же про молчание, пока ждём именно мастера.
    'silence': answers == null || visit.deal.turn != 'master'
        ? null
        : {
            'result': answers.silenceAccepts ? 'accepted' : 'expired',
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
    (row) => row['side'] == 'master' && row['status'] == 'pending',
  );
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

const _open = "('pending', 'accepted', 'working')";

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

Future<Row> _loadMonth(
  Session db,
  Payments payments,
  int user,
  String side,
  DateTime month,
  DateTime now,
) async {
  final edges = await db.row(
    'SELECT min(starts_at) AS first, max(starts_at) AS last '
    'FROM bookings WHERE ${side}_id = @user',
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
      'AND b.starts_at >= @from::timestamptz AND b.starts_at < @to::timestamptz '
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
