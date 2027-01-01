import 'package:postgres/postgres.dart';

import 'db.dart';
import 'http.dart';
import 'payments.dart';
import 'schedule.dart';

/// Одно время хотят несколько клиентов: кому оно достаётся и что с остальными.
///
/// Мастер отдал время одному или закрыл его в расписании: остальные заявки
/// получают статус `moving`, и им подбирают другое.

/// Замок на всё, что решает судьбу времени мастера. Порядок везде один, иначе
/// две операции будут ждать друг друга вечно: клиент (`users`), мастер, его
/// заявки по возрастанию id, платёж. С [booking] берёт и эту запись,
/// даже если она уже не заявка.
///
/// false, если мастера нет.
Future<bool> lockMaster(Session tx, int master, {int? booking}) async {
  final found = await tx.row(
    'SELECT 1 AS yes FROM masters WHERE id = @id FOR NO KEY UPDATE',
    {'id': master},
  );
  await tx.rows(
    "SELECT 1 AS yes FROM bookings WHERE master_id = @id AND (status IN "
    "('pending', 'moving') OR id = @booking::bigint) ORDER BY id FOR UPDATE",
    {'id': master, 'booking': booking},
  );
  return found != null;
}

/// Проверяет все заявки мастера после того, как его время изменилось: принял
/// кого-то или поменял расписание. Вызывать под [lockMaster]. Возвращает,
/// скольким заявкам теперь подбирают другое время.
///
/// Время, за которое ещё платят, здесь не считается занятым: деньги могут
/// и не прийти.
Future<int> refreshRequests(
  Session tx,
  int master,
  Settings settings,
  DateTime now,
) async {
  final time = await MasterTime.load(tx, master, now);
  final rows = await tx.rows(
    '''
    SELECT b.id, b.status, b.starts_at, b.ends_at, b.move_round,
      (SELECT jsonb_agg(jsonb_build_object('start', o.starts_at, 'end', o.ends_at))
        FROM move_options o WHERE o.booking_id = b.id AND o.round = b.move_round)
        AS options
    FROM bookings b
    WHERE b.master_id = @id AND (b.status = 'pending' AND NOT b.holds
      OR b.status = 'moving' AND b.turn = 'client')
    ORDER BY b.id
    ''',
    {'id': master},
  );
  var moved = 0;
  for (final row in rows) {
    final id = row['id'] as int;
    final start = row['starts_at'] as DateTime;
    final end = row['ends_at'] as DateTime;
    final canPropose = row['move_round'] as int < settings['move_rounds_max'];
    if (row['status'] == 'pending') {
      final window = (start: start, end: start.add(windowLength));
      final isTaken = time.isTaken(window);
      if (isTaken || !time.worksAt(window)) {
        await _startMove(
          tx,
          id,
          isTaken ? 'taken' : 'schedule',
          settings,
          now,
          canPropose: canPropose,
        );
        moved++;
      } else if (end.isAfter(window.end)) {
        // Мастер просил под эту работу ещё и соседние окна, а потом занял их.
        final more = (start: window.end, end: end);
        if (time.isTaken(more) || !time.worksAt(more)) {
          await tx.rows(
            'UPDATE bookings SET ends_at = @end::timestamptz WHERE id = @id',
            {'id': id, 'end': window.end},
          );
        }
      }
      continue;
    }
    final options = (row['options'] as List? ?? const []).cast<Row>();
    final from = now.add(settings.lead);
    final isOver =
        options.isNotEmpty &&
        !options.any((option) {
          final range = (
            start: DateTime.parse(option['start'] as String),
            end: DateTime.parse(option['end'] as String),
          );
          return !range.start.isBefore(from) &&
              time.worksAt(range) &&
              !time.isTaken(range);
        });
    // Все варианты разобрали: пусть мастер предложит ещё.
    if (isOver && canPropose) {
      await tx.rows(
        "UPDATE bookings SET turn = 'master', "
        'respond_by = @answer::timestamptz WHERE id = @id',
        {'id': id, 'answer': settings.answerBy(now)},
      );
      await tx.rows('DELETE FROM move_options WHERE booking_id = @id', {
        'id': id,
      });
      await logBooking(tx, id, 'move_again', 'system', now);
    }
  }
  return moved;
}

/// [canPropose] false: мастер уже предлагал сколько мог, выбирает сам клиент.
Future<void> _startMove(
  Session tx,
  int id,
  String reason,
  Settings settings,
  DateTime now, {
  required bool canPropose,
}) async {
  await tx.rows('DELETE FROM move_options WHERE booking_id = @id', {'id': id});
  await tx.rows(
    '''
    UPDATE bookings SET status = 'moving', move_reason = @reason, turn = @turn,
      respond_by = @answer::timestamptz, arrive_at = NULL,
      ends_at = starts_at + interval '3 hours'
    WHERE id = @id
    ''',
    {
      'id': id,
      'reason': reason,
      'turn': canPropose ? 'master' : 'client',
      'answer': canPropose ? settings.answerBy(now) : chooseBy(settings, now),
    },
  );
  await logBooking(tx, id, 'moving_$reason', 'system', now);
}

/// До какого времени клиент выбирает.
DateTime chooseBy(Settings settings, DateTime now) =>
    now.add(Duration(hours: settings['move_choose_hours']));

/// Сроки переноса: мастер ничего не предложил, дальше выбирает клиент.
/// Клиент не выбрал: заявка закрывается. Возвращает, сколько их было.
Future<int> closeMoves(Session db, DateTime now) async {
  final silent = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings WHERE status = 'moving' AND turn = 'master'
        AND respond_by <= @now::timestamptz ORDER BY id FOR UPDATE
    ), late AS (
      UPDATE bookings b SET turn = 'client', move_silent_at = b.respond_by,
        respond_by = @now::timestamptz
          + make_interval(hours => setting('move_choose_hours'))
      FROM due WHERE b.id = due.id AND b.status = 'moving' AND b.turn = 'master'
      RETURNING b.id, b.move_silent_at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'move_silent', 'system', move_silent_at FROM late
    )
    SELECT id FROM late
    ''',
    {'now': now},
  );
  final expired = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings WHERE status = 'moving' AND turn = 'client'
        AND respond_by <= @now::timestamptz ORDER BY id FOR UPDATE
    ), late AS (
      UPDATE bookings b SET status = 'expired'
      FROM due WHERE b.id = due.id AND b.status = 'moving' AND b.turn = 'client'
      RETURNING b.id, b.respond_by
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'expired', 'system', respond_by FROM late
    )
    SELECT id FROM late
    ''',
    {'now': now},
  );
  return silent.length + expired.length;
}

/// Не ответил вовремя: время закрепляется за тем, кто попросил его раньше,
/// событие `no_answer`. Остальным на это время подбирают другое. Заявок
/// за пределами зоны это не касается.
///
/// Пока за окно платит другой клиент, ждём, чем кончится.
Future<int> acceptSilent(Pool<void> db, DateTime now) async {
  const late = '''
    FROM bookings WHERE status = 'pending' AND NOT holds
      AND respond_by <= @now::timestamptz
      AND coalesce(travel_level, 'inside') IN ('inside', 'near')''';
  final masters = await db.rows('SELECT DISTINCT master_id $late', {
    'now': now,
  });
  var count = 0;
  for (final found in masters) {
    final master = found['master_id'] as int;
    count += await db.runTx((tx) async {
      await lockMaster(tx, master);
      final settings = await Settings.load(tx);
      var accepted = 0;
      while (true) {
        final time = await MasterTime.load(tx, master, now);
        final rows = await tx.rows(
          'SELECT id, starts_at, respond_by $late AND master_id = @master '
          'ORDER BY requested_at, id',
          {'now': now, 'master': master},
        );
        final next = rows.where((row) {
          final start = row['starts_at'] as DateTime;
          return !time.isBusy((start: start, end: start.add(windowLength)));
        }).firstOrNull;
        if (next == null) return accepted;
        final id = next['id'] as int;
        final at = next['respond_by'] as DateTime;
        await tx.rows(
          "UPDATE bookings SET status = 'accepted', auto_accepted = true, "
          "ends_at = starts_at + interval '3 hours' WHERE id = @id",
          {'id': id},
        );
        await logBooking(tx, id, 'auto_accepted', 'system', at);
        await tx.rows(
          'INSERT INTO rating_events (master_id, booking_id, kind, at) '
          "VALUES (@master, @id, 'no_answer', @at::timestamptz) "
          'ON CONFLICT (booking_id, kind) DO NOTHING',
          {'master': master, 'id': id, 'at': at},
        );
        await refreshRequests(tx, master, settings, now);
        accepted++;
      }
    });
  }
  return count;
}

/// Время записи, которое назвал мастер: окна подряд и примерный час приезда.
typedef VisitTime = ({DateTime start, DateTime end, DateTime? arriveAt});

/// Читает `hours` ([9] или [9, 12] подряд) и `arriveAt` («10:30», внутри
/// первого окна, с шагом в полчаса) из [body]. Занято ли это время,
/// не проверяет.
VisitTime readVisitTime(Map<String, dynamic> body, DateTime day) {
  final hours = body['hours'];
  if (hours is! List ||
      hours.isEmpty ||
      hours.length > windowHours.length ||
      !hours.every(windowHours.contains)) {
    throw ApiError.badRequest;
  }
  final first = hours.first as int;
  for (final (index, hour) in hours.indexed) {
    if (hour != first + index * windowLength.inHours) {
      throw ApiError.badRequest;
    }
  }
  final window = windowAt(day, first);
  DateTime? arriveAt;
  if (body['arriveAt'] case final Object value) {
    final match = value is String
        ? RegExp(r'^(\d\d):(00|30)$').firstMatch(value)
        : null;
    if (match == null) throw ApiError.badRequest;
    arriveAt = timeAt(
      day,
      int.parse(match[1]!),
    ).add(Duration(minutes: int.parse(match[2]!)));
    if (arriveAt.isBefore(window.start) || !arriveAt.isBefore(window.end)) {
      throw ApiError.badRequest;
    }
  }
  return (
    start: window.start,
    end: window.start.add(windowLength * hours.length),
    arriveAt: arriveAt,
  );
}

/// Запасные времена из запроса: `[{"day": "2027-01-05", "hour": 9}]`.
/// Свободны ли они, не проверяет.
List<TimeRange> readSpares(Object? value, Settings settings) {
  if (value == null) return const [];
  if (value is! List || value.length > settings['spare_times_max']) {
    throw ApiError.badRequest;
  }
  final times = [
    for (final item in value)
      if (item is Map<String, dynamic> && windowHours.contains(item['hour']))
        windowAt(parseDay(item['day']), item['hour'] as int)
      else
        throw ApiError.badRequest,
  ];
  if ({for (final time in times) time.start}.length < times.length) {
    throw ApiError.badRequest;
  }
  return times;
}

/// Заменяет весь список запасных времён. Главное [main] в него не входит.
Future<void> saveSpares(
  Session tx,
  int booking,
  List<TimeRange> times, {
  required DateTime main,
}) async {
  await tx.rows('DELETE FROM spare_times WHERE booking_id = @id', {
    'id': booking,
  });
  for (final time in times) {
    if (time.start.isAtSameMomentAs(main)) throw ApiError.badRequest;
    await tx.rows('INSERT INTO spare_times VALUES (@id, @start::timestamptz)', {
      'id': booking,
      'start': time.start,
    });
  }
}

/// Отмечает, на какие запасные времена запись можно поставить сейчас, и какое
/// из них ближе всего к нынешнему. Само время этой записи ей не мешает.
void markSpares(
  Row row,
  int booking,
  MasterTime time,
  Settings settings,
  DateTime now,
) {
  final list = row['spare_times'] as List?;
  if (list == null) return;
  final others = time.without(booking);
  final start = row['starts_at'] as DateTime;
  // Принятую запись на «через пару часов» не переносим: клиент не успеет
  // узнать.
  final from = now.add(
    row['status'] == 'accepted'
        ? Duration(hours: settings['shift_hours'])
        : settings.lead,
  );
  final spares = [
    for (final text in list)
      if (DateTime.parse(text as String) case final at)
        <String, dynamic>{
          'startsAt': at,
          'endsAt': at.add(windowLength),
          'free':
              others.isFree((
                start: at,
                end: at.add(windowLength),
              ), from: from) &&
              !dayOf(at).isAfter(settings.lastDay(now)),
          'best': false,
        },
  ];
  int distance(Row spare) =>
      (spare['startsAt'] as DateTime).difference(start).inMinutes.abs();
  Row? best;
  for (final spare in spares) {
    if (!(spare['free'] as bool)) continue;
    if (best == null || distance(spare) < distance(best)) best = spare;
  }
  best?['best'] = true;
  row['spare_times'] = spares;
}

/// Ставит запись на запасное время: прежнее теперь само запасное.
Future<void> swapSpare(Session tx, int booking, DateTime start) async {
  await tx.rows(
    'INSERT INTO spare_times SELECT id, starts_at FROM bookings '
    'WHERE id = @id ON CONFLICT DO NOTHING',
    {'id': booking},
  );
  await tx.rows(
    'DELETE FROM spare_times WHERE booking_id = @id '
    'AND starts_at = @start::timestamptz',
    {'id': booking, 'start': start},
  );
  // Вернулись на главное: снова null.
  await tx.rows(
    'UPDATE bookings SET starts_at = @start::timestamptz, '
    "ends_at = @start::timestamptz + interval '3 hours', wanted_at = "
    'NULLIF(coalesce(wanted_at, starts_at), @start::timestamptz) '
    'WHERE id = @id',
    {'id': booking, 'start': start},
  );
}

/// Ближайшие свободные окна для каждого, кому этот мастер должен предложить
/// другое время. Разным клиентам разные, пока хватает: иначе одно окно
/// снова захотят все.
Future<Map<int, List<TimeRange>>> suggestTimes(
  Session db,
  int master,
  MasterTime time,
  Settings settings,
  DateTime now,
) async {
  final rows = await db.rows(
    "SELECT id, starts_at FROM bookings WHERE master_id = @id AND status = 'moving' "
    "AND turn = 'master' ORDER BY requested_at, id",
    {'id': master},
  );
  if (rows.isEmpty) return const {};
  final free = [
    for (final MapEntry(key: day, value: hours)
        in time.windows(now, settings).free.entries)
      for (final hour in hours) windowAt(day, hour),
  ];
  // Это уже предложили другим, и они думают.
  final used = {
    for (final row in await db.rows(
      'SELECT o.starts_at FROM move_options o '
      'JOIN bookings b ON b.id = o.booking_id AND b.move_round = o.round '
      "WHERE b.master_id = @id AND b.status = 'moving' AND b.turn = 'client'",
      {'id': master},
    ))
      row['starts_at'] as DateTime,
  };
  final result = <int, List<TimeRange>>{};
  for (final row in rows) {
    final wanted = row['starts_at'] as DateTime;
    int distance(TimeRange range) =>
        range.start.difference(wanted).inMinutes.abs();
    final near = [...free]..sort((a, b) => distance(a) - distance(b));
    final picked =
        [
            ...near.where((range) => !used.contains(range.start)),
            ...near.where((range) => used.contains(range.start)),
          ].take(settings['move_options_max']).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    used.addAll([for (final range in picked) range.start]);
    result[row['id'] as int] = picked;
  }
  return result;
}
