import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';
import 'reliability.dart';

/// Когда мастер свободен и до какого времени он должен ответить.
///
/// День здесь это `DateTime.utc(год, месяц, число)`: просто число
/// в календаре Ташкента, без времени.

/// Окна записи: час начала, каждое по три часа.
const windowHours = [9, 12, 15, 18];
const windowLength = Duration(hours: 3);

/// В Узбекистане часы не переводят, поэтому сдвиг всегда один.
const _tashkent = Duration(hours: 5);

typedef Clock = DateTime Function();

/// Какой сейчас день в Ташкенте.
DateTime dayOf(DateTime time) {
  final local = time.toUtc().add(_tashkent);
  return DateTime.utc(local.year, local.month, local.day);
}

/// Момент, когда в Ташкенте в этот [day] столько часов.
DateTime timeAt(DateTime day, int hour) =>
    day.add(Duration(hours: hour)).subtract(_tashkent);

/// 2027-01-05
String dayText(DateTime day) => day.toIso8601String().substring(0, 10);

/// День из запроса. Несуществующий (30 февраля) не принимаем.
DateTime parseDay(Object? value) {
  final day = value is String && RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(value)
      ? DateTime.tryParse('${value}T00:00:00Z')
      : null;
  if (day == null || dayText(day) != value) throw ApiError.badRequest;
  return day;
}

/// Сроки из таблицы `settings`. Читаем каждый раз: их меняют прямо в базе.
class Settings {
  Settings(this._values);

  static Future<Settings> load(Session db) async => Settings({
    for (final row in await db.rows('SELECT key, value FROM settings'))
      row['key'] as String: row['value'] as int,
  });

  final Map<String, int> _values;

  int operator [](String key) => _values[key]!;

  Duration get respond => Duration(minutes: this['respond_minutes']);
  Duration get lead => Duration(minutes: this['lead_minutes']);

  DateTime lastDay(DateTime now) =>
      dayOf(now).add(Duration(days: this['days_ahead']));

  /// То же, что [answerBy], но всегда до начала окна.
  DateTime answerBefore(DateTime start, DateTime now) {
    final time = answerBy(now);
    return time.isBefore(start) ? time : start;
  }

  /// Срок ответа на заявку, отправленную в [now]. Ночью часы стоят: остаток
  /// времени идёт с утра. Начало окна срок ограничивает отдельно.
  DateTime answerBy(DateTime now) {
    var left = respond;
    var time = now;
    var day = dayOf(now);
    // Часы для ответа не заданы: считаем подряд.
    if (this['respond_from'] >= this['respond_to']) return now.add(left);
    while (true) {
      final opens = timeAt(day, this['respond_from']);
      final closes = timeAt(day, this['respond_to']);
      if (time.isBefore(opens)) time = opens;
      if (time.isBefore(closes)) {
        final today = closes.difference(time);
        if (left <= today) return time.add(left);
        left -= today;
      }
      day = day.add(const Duration(days: 1));
    }
  }
}

/// Свободные окна мастеров [ids]: мастер, день, часы начала.
/// Дней без свободных окон в ответе нет.
Future<Map<int, Map<DateTime, List<int>>>> freeWindows(
  Session db,
  List<int> ids, {
  required Settings settings,
  required DateTime now,
  required DateTime lastDay,
}) async {
  final today = dayOf(now);
  final values = {
    'ids': TypedValue(Type.bigIntegerArray, ids),
    'from': dayText(today),
  };
  final hours = <int, Set<(int, int)>>{};
  for (final row in await db.rows(
    'SELECT master_id, weekday, hour FROM master_hours '
    'WHERE master_id = ANY(@ids)',
    {'ids': values['ids']},
  )) {
    (hours[row['master_id'] as int] ??= {}).add((
      row['weekday'] as int,
      row['hour'] as int,
    ));
  }
  final off = {
    for (final row in await db.rows(
      'SELECT master_id, day::text AS day FROM days_off '
      'WHERE master_id = ANY(@ids) AND day >= @from::date',
      values,
    ))
      (row['master_id'] as int, row['day'] as String),
  };
  final busy = <int, List<(DateTime, DateTime)>>{};
  for (final row in await db.rows(
    'SELECT master_id, starts_at, ends_at FROM bookings '
    'WHERE master_id = ANY(@ids) AND ends_at > @now::timestamptz '
    "AND status IN ('pending', 'accepted', 'working')",
    {'ids': values['ids'], 'now': now},
  )) {
    (busy[row['master_id'] as int] ??= []).add((
      row['starts_at'] as DateTime,
      row['ends_at'] as DateTime,
    ));
  }

  final opensFrom = now.add(settings.lead);
  bool isFree(int id, DateTime day, int hour) {
    final own = hours[id];
    if (own != null && !own.contains((day.weekday, hour))) return false;
    final start = timeAt(day, hour);
    if (start.isBefore(opensFrom)) return false;
    final end = start.add(windowLength);
    return !(busy[id] ?? const []).any(
      (taken) => taken.$1.isBefore(end) && taken.$2.isAfter(start),
    );
  }

  return {
    for (final id in ids)
      id: {
        for (
          var day = today;
          !day.isAfter(lastDay);
          day = day.add(const Duration(days: 1))
        )
          if (!off.contains((id, dayText(day))))
            if ([
                  for (final hour in windowHours)
                    if (isFree(id, day, hour)) hour,
                ]
                case final free when free.isNotEmpty)
              day: free,
      },
  };
}

/// Кто из мастеров [ids] свободен хотя бы раз до конца воскресенья.
Future<Set<int>> freeThisWeek(Session db, List<int> ids, DateTime now) async {
  if (ids.isEmpty) return const {};
  final settings = await Settings.load(db);
  final today = dayOf(now);
  final sunday = today.add(Duration(days: DateTime.sunday - today.weekday));
  final last = settings.lastDay(now);
  final free = await freeWindows(
    db,
    ids,
    settings: settings,
    now: now,
    lastDay: sunday.isBefore(last) ? sunday : last,
  );
  return {
    for (final MapEntry(key: id, value: days) in free.entries)
      if (days.isNotEmpty) id,
  };
}

/// Свободное время мастера для всех и расписание для него самого.
void addScheduleRoutes(Router router, Pool<void> db, Clock clock) {
  router.get('/masters/<id|[0-9]+>/slots', (_, String id) async {
    final master = int.tryParse(id);
    final found = master == null
        ? null
        : await db.row('SELECT id FROM masters WHERE id = @id', {'id': master});
    if (master == null || found == null) throw ApiError.notFound;
    final now = clock();
    final settings = await Settings.load(db);
    final lastDay = settings.lastDay(now);
    final paused = await pausedUntil(db, master, now);
    final free = await freeWindows(
      db,
      [master],
      settings: settings,
      now: now,
      lastDay: lastDay,
    );
    return json({
      // На паузе заявок нет ни на какой день, поэтому и окон тоже.
      'pausedUntil': paused,
      'from': dayText(dayOf(now)),
      'to': dayText(lastDay),
      // Если окно начнётся раньше, ответ будет до его начала.
      'answerBy': settings.answerBy(now),
      'days': [
        if (paused == null)
          for (final MapEntry(key: day, value: hours) in free[master]!.entries)
            {'day': dayText(day), 'hours': hours},
      ],
    });
  });

  router.get('/me/schedule', (Request request) async {
    final user = await requireMaster(request, db);
    return json(await _loadSchedule(db, user, clock()));
  });

  router.put('/me/schedule', (Request request) async {
    final user = await requireMaster(request, db);
    final body = await readJson(request);
    final hours = _readHours(body['hours']);
    final list = body['daysOff'];
    if (list is! List || list.length > 400) throw ApiError.badRequest;
    final daysOff = {for (final day in list) parseDay(day)};

    final now = clock();
    await db.runTx((tx) async {
      // Запись к этому мастеру берёт ту же строку: пока меняем дни,
      // новая заявка на них не появится.
      await tx.rows(
        'SELECT 1 AS yes FROM masters WHERE id = @id FOR NO KEY UPDATE',
        {'id': user},
      );
      final before = await _loadSchedule(tx, user, now);
      final known = {...before['daysOff'] as List<String>};
      final from = before['from'] as String;
      final to = before['to'] as String;
      final added = <String>[];
      for (final day in daysOff.map(dayText)) {
        // Форму открыли вчера: прошедший день уже не важен.
        if (day.compareTo(from) < 0) continue;
        if (known.contains(day)) continue;
        if (day.compareTo(to) > 0) throw ApiError.badRequest;
        added.add(day);
      }
      if ((before['bookedDays'] as List).any(added.contains)) {
        throw const ApiError(409, 'dayBooked');
      }
      if ((before['waitingDays'] as List).any(added.contains)) {
        throw const ApiError(409, 'dayWaiting');
      }

      await tx.rows('DELETE FROM master_hours WHERE master_id = @id', {
        'id': user,
      });
      // Все окна всех дней это «строк нет», так их и храним.
      if (hours.length < 7 * windowHours.length) {
        for (final (weekday, hour) in hours) {
          await tx.rows('INSERT INTO master_hours VALUES (@id, @day, @hour)', {
            'id': user,
            'day': weekday,
            'hour': hour,
          });
        }
      }
      await tx.rows(
        'DELETE FROM days_off WHERE master_id = @id AND day >= @from::date '
        'AND NOT (day::text = ANY(@keep))',
        {'id': user, 'from': from, 'keep': textArray(daysOff.map(dayText))},
      );
      await tx.rows(
        'INSERT INTO days_off SELECT @id::bigint, day::date '
        'FROM unnest(@days) AS day ON CONFLICT DO NOTHING',
        {'id': user, 'days': textArray(added)},
      );
    });
    return json(await _loadSchedule(db, user, now));
  });
}

/// Вошедший, у которого есть анкета мастера.
Future<int> requireMaster(Request request, Session db) async {
  final user = await requireUser(request, db);
  final found = await db.row('SELECT id FROM masters WHERE id = @id', {
    'id': user,
  });
  if (found == null) throw const ApiError(409, 'noMaster');
  return user;
}

/// Семь списков с понедельника: часы начала рабочих окон.
Set<(int, int)> _readHours(Object? value) {
  if (value is! List || value.length != 7) throw ApiError.badRequest;
  final hours = <(int, int)>{};
  for (final (index, day) in value.indexed) {
    if (day is! List || !day.every(windowHours.contains)) {
      throw ApiError.badRequest;
    }
    hours.addAll([for (final hour in day) (index + 1, hour as int)]);
  }
  // Пустое расписание в базе значит «работает всегда», сохранять его нельзя.
  if (hours.isEmpty) throw const ApiError(409, 'noHours');
  return hours;
}

Future<Row> _loadSchedule(Session db, int master, DateTime now) async {
  final settings = await Settings.load(db);
  final from = dayText(dayOf(now));
  final values = {'id': master, 'from': from};
  final rows = await db.rows(
    'SELECT weekday, hour FROM master_hours WHERE master_id = @id '
    'ORDER BY hour',
    {'id': master},
  );
  final off = await db.rows(
    'SELECT day::text AS day FROM days_off '
    'WHERE master_id = @id AND day >= @from::date ORDER BY day',
    values,
  );
  final taken = await db.rows('''
    SELECT DISTINCT (starts_at AT TIME ZONE 'Asia/Tashkent')::date::text AS day,
      status = 'pending' AS waiting
    FROM bookings
    WHERE master_id = @id AND status IN ('pending', 'accepted', 'working')
      AND (starts_at AT TIME ZONE 'Asia/Tashkent')::date >= @from::date
    ORDER BY day
    ''', values);
  List<String> days(bool waiting) => [
    for (final row in taken)
      if (row['waiting'] == waiting) row['day'] as String,
  ];
  return {
    'from': from,
    'to': dayText(settings.lastDay(now)),
    'hours': [
      for (var weekday = 1; weekday <= 7; weekday++)
        rows.isEmpty
            ? windowHours
            : [
                for (final row in rows)
                  if (row['weekday'] == weekday) row['hour'] as int,
              ],
    ],
    'daysOff': [for (final row in off) row['day'] as String],
    // Эти дни выходными не сделать: там уже есть записи и заявки.
    'bookedDays': days(false),
    'waitingDays': days(true),
  };
}
