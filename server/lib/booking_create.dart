import 'dart:math';

import 'package:postgres/postgres.dart';

import 'account.dart';
import 'blocks.dart';
import 'booking_times.dart';
import 'db.dart';
import 'deadlines.dart';
import 'http.dart';
import 'moves.dart';
import 'payments.dart';
import 'reliability.dart';
import 'schedule.dart';
import 'work_pay.dart';
import 'zones.dart';

/// Новая заявка к мастеру. Возвращает её номер.
Future<int> createBooking(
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
      // Блокировка берёт те же строки: либо она уже видна, либо сама закроет
      // эту заявку.
      await checkReachable(tx, master, now);
      await checkReachable(tx, user, now);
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
          'SELECT 1 AS yes FROM works WHERE id = @id AND master_id = @master '
          'AND hidden_at IS NULL',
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
      if (!isOpen(time, window, settings, now)) {
        throw const ApiError(409, 'slotClosed');
      }
      final spares = readSpares(body['spare'], settings);
      checkSpares(spares, time, settings, now);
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
    throw timeError(error) ?? error;
  }
}
