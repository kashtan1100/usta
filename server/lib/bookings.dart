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
import 'schedule.dart';

/// Запись к мастеру: заявка, ответ, отмена.
///
/// Каждый адрес отвечает только участнику записи, остальным notFound.
void addBookingRoutes(Router router, Pool<void> db, Clock clock) {
  /// Свои записи с обеих сторон, поле `side` говорит, кто я в этой записи.
  router.get('/bookings', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    return json(await _loadBookings(db, user, now: now));
  });

  router.get('/bookings/<id|[0-9]+>', (Request request, String id) async {
    final user = await requireUser(request, db);
    await closeOverdue(db, clock());
    return json(await _loadBooking(db, user, _id(id)));
  });

  router.post('/bookings', (Request request) async {
    final user = await requireUser(request, db);
    final id = await _create(db, user, await readJson(request), clock());
    return json(await _loadBooking(db, user, id));
  });

  for (final action in _Action.values) {
    router.post('/bookings/<id|[0-9]+>/${action.name}', (
      Request request,
      String id,
    ) async {
      final user = await requireUser(request, db);
      await _change(db, user, _id(id), action, clock());
      return json(await _loadBooking(db, user, _id(id)));
    });
  }
}

/// Закрепляет заявки, на которые мастер не ответил вовремя. Возвращает,
/// сколько их было.
///
/// Всё одним запросом: статус, журнал и событие рейтинга появляются вместе.
/// Вызывать можно сколько угодно раз и одновременно, второй раз ту же заявку
/// запрос уже не найдёт. Время событий это срок, а не момент вызова:
/// сервер мог быть выключен.
Future<int> closeOverdue(Session db, DateTime now) async {
  final closed = await db.rows(
    '''
    WITH late AS (
      UPDATE bookings SET status = 'accepted', auto_accepted = true
      WHERE status = 'pending' AND respond_by <= @now::timestamptz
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
  return closed.length;
}

/// Следит за сроками, пока сервер работает, даже если приложения закрыты.
/// Первый раз сразу: пока сервер был выключен, сроки могли пройти.
Timer watchOverdue(
  Session db, {
  Clock clock = DateTime.now,
  Duration every = const Duration(seconds: 10),
}) {
  var busy = false;
  Future<void> check() async {
    if (busy) return;
    busy = true;
    try {
      await closeOverdue(db, clock());
    } catch (error) {
      // База недоступна: попробуем в следующий раз.
      stderr.writeln('Сроки ответа: $error');
    } finally {
      busy = false;
    }
  }

  unawaited(check());
  return Timer.periodic(every, (_) => check());
}

int _id(String text) => int.tryParse(text) ?? (throw ApiError.notFound);

Future<int> _create(
  Pool<void> db,
  int user,
  Map<String, dynamic> body,
  DateTime now,
) async {
  final master = body.integer('masterId', min: 1);
  final work = body['workId'] == null ? null : body.integer('workId', min: 1);
  final task = body.text('task', max: 1000);
  final address = body.text('address');
  final photos = body.texts('photos');
  final day = parseDay(body['day']);
  final hour = body.integer('hour');
  if (!windowHours.contains(hour) || !images.containsAll(photos)) {
    throw ApiError.badRequest;
  }
  if (master == user) throw const ApiError(409, 'ownBooking');
  // Чужая просроченная заявка не должна считаться ожидающей.
  await closeOverdue(db, now);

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
      if (work != null) {
        final own = await tx.row(
          'SELECT 1 AS yes FROM works WHERE id = @id AND master_id = @master',
          {'id': work, 'master': master},
        );
        if (own == null) throw ApiError.badRequest;
      }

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
      final settings = await Settings.load(tx);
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

      final answerBy = settings.answerBy(now);
      final row = await tx.row(
        '''
        INSERT INTO bookings (client_id, master_id, work_id, task, photos,
          address, starts_at, ends_at, respond_by, arrival_code, created_at)
        VALUES (@client, @master, @work, @task, @photos, @address,
          @start::timestamptz, @end::timestamptz, @answer::timestamptz, @code,
          @now::timestamptz)
        RETURNING id
        ''',
        {
          'client': user,
          'master': master,
          'work': work,
          'task': task,
          'photos': textArray(photos),
          'address': address,
          'start': start,
          'end': end,
          'answer': answerBy.isBefore(start) ? answerBy : start,
          'code': '${Random.secure().nextInt(10000)}'.padLeft(4, '0'),
          'now': now,
        },
      );
      final id = row!['id'] as int;
      await _log(tx, id, 'created', 'client', now);
      return id;
    });
  } on ServerException catch (error) {
    // Последнее слово за ограничением базы `bookings_no_overlap`.
    if (error.code == '23P01') throw const ApiError(409, 'slotTaken');
    rethrow;
  }
}

/// Что можно сделать с записью. Имя это и адрес.
enum _Action {
  accept('master', 'accepted'),
  decline('master', 'declined'),
  cancel('client', 'cancelled');

  const _Action(this.actor, this.status);

  final String actor;

  /// Новый статус и он же запись в журнале.
  final String status;
}

Future<void> _change(
  Pool<void> db,
  int user,
  int id,
  _Action action,
  DateTime now,
) async {
  // Срок вышел секунду назад, а таймер ещё не сработал.
  await closeOverdue(db, now);
  await db.runTx((tx) async {
    final booking = await tx.row(
      'SELECT status, auto_accepted, ends_at FROM bookings WHERE id = @id '
      'AND ${action.actor}_id = @user FOR UPDATE',
      {'id': id, 'user': user},
    );
    if (booking == null) throw ApiError.notFound;
    final status = booking['status'] as String;
    final auto = booking['auto_accepted'] as bool;
    if (action.actor == 'master' && auto) {
      throw const ApiError(409, 'answerExpired');
    }
    // Нажали дважды или повторили после обрыва связи.
    if (status == action.status) return;

    if (action == _Action.cancel) {
      if (status != 'pending' && status != 'accepted') {
        throw const ApiError(409, 'bookingChanged');
      }
      // Окно закончилось: теперь можно только сказать «не пришёл».
      if (!now.isBefore(booking['ends_at'] as DateTime)) {
        throw const ApiError(409, 'cancelClosed');
      }
    } else if (status != 'pending') {
      throw const ApiError(409, 'bookingChanged');
    }
    await tx.rows('UPDATE bookings SET status = @status WHERE id = @id', {
      'status': action.status,
      'id': id,
    });
    await _log(tx, id, action.status, action.actor, now);
  });
}

/// Журнал записи, только дописывается.
Future<void> _log(Session tx, int id, String kind, String actor, DateTime at) =>
    tx.rows(
      'INSERT INTO booking_events (booking_id, kind, actor, at) '
      'VALUES (@id, @kind, @actor, @at::timestamptz)',
      {'id': id, 'kind': kind, 'actor': actor, 'at': at},
    );

/// Код прихода отдаём только клиенту и только после ответа мастера.
/// Адрес мастер видит, пока запись в силе.
const _select =
    '''
  SELECT b.id, s.side, b.status, b.auto_accepted AS "autoAccepted",
    b.starts_at AS "startsAt", b.ends_at AS "endsAt",
    b.respond_by AS "respondBy", b.created_at AS "createdAt",
    b.task, b.photos,
    CASE WHEN s.side = 'client' OR b.status NOT IN ('declined', 'cancelled')
      THEN b.address ELSE '' END AS address,
    CASE WHEN s.side = 'client' AND b.status = 'accepted'
      THEN b.arrival_code END AS "arrivalCode",
    b.master_id AS "masterId", m.full_name AS "masterName",
    b.client_id AS "clientId", c.name AS "clientName",
    (SELECT $workJson FROM works WHERE id = b.work_id) AS work
  FROM bookings b
  JOIN masters m ON m.id = b.master_id
  JOIN users c ON c.id = b.client_id
  CROSS JOIN LATERAL (SELECT CASE WHEN b.client_id = @user::bigint
    THEN 'client' ELSE 'master' END AS side) s
  WHERE (b.client_id = @user::bigint OR b.master_id = @user::bigint)
''';

Future<Row> _loadBooking(Session db, int user, int id) async =>
    await db.row('$_select AND b.id = @id', {'user': user, 'id': id}) ??
    (throw ApiError.notFound);

/// Все действующие записи и 30 последних закрытых за месяц.
Future<List<Row>> _loadBookings(
  Session db,
  int user, {
  required DateTime now,
}) async => [
  ...await db.rows(
    "$_select AND b.status IN ('pending', 'accepted', 'working') "
    'ORDER BY b.starts_at, b.id',
    {'user': user},
  ),
  ...await db.rows(
    "$_select AND b.status NOT IN ('pending', 'accepted', 'working') "
    'AND b.starts_at > @since::timestamptz '
    'ORDER BY b.starts_at DESC, b.id DESC LIMIT 30',
    {'user': user, 'since': now.subtract(const Duration(days: 30))},
  ),
];
