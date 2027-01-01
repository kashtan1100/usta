import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'blocks.dart';
import 'db.dart';
import 'http.dart';
import 'moves.dart';
import 'reliability.dart';

/// Когда мастер свободен и до какого времени он должен ответить.
///
/// День здесь это `DateTime.utc(год, месяц, число)`: просто число
/// в календаре Ташкента, без времени.

/// Окна записи: час начала, каждое по три часа.
const windowHours = [9, 12, 15, 18];

/// Одно окно записи.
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

  /// Читает все настройки из таблицы `settings`.
  static Future<Settings> load(Session db) async => Settings({
    for (final row in await db.rows('SELECT key, value FROM settings'))
      row['key'] as String: row['value'] as int,
  });

  final Map<String, int> _values;

  /// Настройка по имени. Она обязана быть в базе.
  int operator [](String key) => _values[key]!;

  /// Сколько у мастера времени на ответ.
  Duration get respond => Duration(minutes: this['respond_minutes']);

  /// За сколько до начала окна записаться уже нельзя.
  Duration get lead => Duration(minutes: this['lead_minutes']);

  /// Последний день, на который можно записаться.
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

/// Отрезок времени: [end] уже не входит.
typedef TimeRange = ({DateTime start, DateTime end});

/// Окно целиком.
TimeRange windowAt(DateTime day, int hour) {
  final start = timeAt(day, hour);
  return (start: start, end: start.add(windowLength));
}

/// Окна по дням. Дней без окон здесь нет.
typedef Windows = Map<DateTime, List<int>>;

/// Время одного мастера: когда он работает и что уже занято. Заявки без
/// ответа время не занимают. Решать по этому можно только под замком мастера
/// (`lockMaster`), иначе всё успеет измениться.
class MasterTime {
  MasterTime._(this._hours, this._off, this._busy);

  /// null: работает всегда.
  final Set<(int, int)>? _hours;
  final Set<String> _off;
  final List<({int booking, DateTime start, DateTime end, bool held})> _busy;

  /// То же время, но без записи [booking]: самой себе она не мешает.
  MasterTime without(int booking) => MasterTime._(_hours, _off, [
    for (final busy in _busy)
      if (busy.booking != booking) busy,
  ]);

  /// Читает время сразу нескольких мастеров.
  static Future<Map<int, MasterTime>> loadAll(
    Session db,
    Iterable<int> masters,
    DateTime now,
  ) async {
    final ids = TypedValue(Type.bigIntegerArray, masters.toList());
    final hours = <int, Set<(int, int)>>{};
    for (final row in await db.rows(
      'SELECT master_id, weekday, hour FROM master_hours '
      'WHERE master_id = ANY(@ids)',
      {'ids': ids},
    )) {
      (hours[row['master_id'] as int] ??= {}).add((
        row['weekday'] as int,
        row['hour'] as int,
      ));
    }
    final off = <int, Set<String>>{};
    for (final row in await db.rows(
      'SELECT master_id, day::text AS day FROM days_off '
      'WHERE master_id = ANY(@ids) AND day >= @from::date',
      {'ids': ids, 'from': dayText(dayOf(now))},
    )) {
      (off[row['master_id'] as int] ??= {}).add(row['day'] as String);
    }
    final busy =
        <int, List<({int booking, DateTime start, DateTime end, bool held})>>{};
    for (final row in await db.rows(
      'SELECT booking_id, master_id, starts_at, ends_at, held FROM busy_times '
      'WHERE master_id = ANY(@ids) AND ends_at > @now::timestamptz',
      {'ids': ids, 'now': now},
    )) {
      (busy[row['master_id'] as int] ??= []).add((
        booking: row['booking_id'] as int,
        start: row['starts_at'] as DateTime,
        end: row['ends_at'] as DateTime,
        held: row['held'] as bool,
      ));
    }
    return {
      for (final id in masters)
        id: MasterTime._(hours[id], off[id] ?? const {}, busy[id] ?? const []),
    };
  }

  /// Читает время одного мастера.
  static Future<MasterTime> load(Session db, int master, DateTime now) async =>
      (await loadAll(db, [master], now))[master]!;

  /// По расписанию в это время мастер работает.
  bool works(DateTime day, int hour) =>
      (_hours?.contains((day.weekday, hour)) ?? true) &&
      !_off.contains(dayText(day));

  /// Все окна отрезка рабочие.
  bool worksAt(TimeRange time) {
    for (
      var start = time.start;
      start.isBefore(time.end);
      start = start.add(windowLength)
    ) {
      if (!works(dayOf(start), hourOf(start))) return false;
    }
    return true;
  }

  /// Занято принятой записью.
  bool isTaken(TimeRange time) =>
      _busy.any((busy) => !busy.held && _overlap(busy.start, busy.end, time));

  /// За это время сейчас платят.
  bool isHeld(TimeRange time) =>
      _busy.any((busy) => busy.held && _overlap(busy.start, busy.end, time));

  /// Занято принятой записью или за это время сейчас платят.
  bool isBusy(TimeRange time) => isTaken(time) || isHeld(time);

  static bool _overlap(DateTime start, DateTime end, TimeRange time) =>
      start.isBefore(time.end) && end.isAfter(time.start);

  /// Можно ли записаться: рабочее, не занято и не раньше [from].
  bool isFree(TimeRange time, {required DateTime from}) =>
      !time.start.isBefore(from) && worksAt(time) && !isBusy(time);

  /// Рабочие окна, на которые ещё не поздно записаться: свободные и занятые.
  /// Выходных и прошедших здесь нет.
  ({Windows free, Windows busy}) windows(
    DateTime now,
    Settings settings, {
    DateTime? lastDay,
  }) {
    final from = now.add(settings.lead);
    final last = lastDay ?? settings.lastDay(now);
    final Windows free = {};
    final Windows busy = {};
    for (
      var day = dayOf(now);
      !day.isAfter(last);
      day = day.add(const Duration(days: 1))
    ) {
      for (final hour in windowHours) {
        final time = windowAt(day, hour);
        if (!works(day, hour) || time.start.isBefore(from)) continue;
        ((isBusy(time) ? busy : free)[day] ??= []).add(hour);
      }
    }
    return (free: free, busy: busy);
  }
}

/// Час в Ташкенте.
int hourOf(DateTime time) => time.toUtc().add(_tashkent).hour;

/// Окна мастера для тех, кто выбирает время: форма заявки и перенос.
///
/// - `days`: свободные. `busy`: занятые, без подробностей.
/// - `spareMax`: сколько запасных времён можно отметить.
/// - `wanted`: сколько клиентов уже просят свободное окно и ждут ответа.
///
/// С [paused] нет ни тех, ни других: заявок мастер сейчас не берёт.
Future<Row> slotsJson(
  Session db,
  int master,
  DateTime now, {
  DateTime? paused,
  bool isClosed = false,
}) async {
  // Мастера заблокировали: окон нет, а почему, клиенту не говорим.
  isClosed = isClosed || paused != null;
  final settings = await Settings.load(db);
  final time = await MasterTime.load(db, master, now);
  final (:free, :busy) = time.windows(now, settings);
  final wanted = await db.rows(
    'SELECT starts_at, count(DISTINCT client_id)::int AS count FROM bookings '
    "WHERE master_id = @id AND status = 'pending' AND NOT holds "
    'AND starts_at > @now::timestamptz GROUP BY starts_at ORDER BY starts_at',
    {'id': master, 'now': now},
  );
  List<Row> list(Windows windows) => [
    if (!isClosed)
      for (final MapEntry(key: day, value: hours) in windows.entries)
        {'day': dayText(day), 'hours': hours},
  ];
  return {
    'pausedUntil': paused,
    'from': dayText(dayOf(now)),
    'to': dayText(settings.lastDay(now)),
    // Если окно начнётся раньше, ответ будет до его начала.
    'answerBy': settings.answerBy(now),
    'spareMax': settings['spare_times_max'],
    'days': list(free),
    'busy': list(busy),
    'wanted': [
      if (!isClosed)
        for (final row in wanted)
          if (row['starts_at'] case final DateTime start
              when free[dayOf(start)]?.contains(hourOf(start)) ?? false)
            {
              'day': dayText(dayOf(start)),
              'hour': hourOf(start),
              'count': row['count'],
            },
    ],
  };
}

/// Кто из мастеров [ids] свободен хотя бы раз до конца воскресенья.
Future<Set<int>> freeThisWeek(Session db, List<int> ids, DateTime now) async {
  if (ids.isEmpty) return const {};
  final settings = await Settings.load(db);
  final today = dayOf(now);
  final sunday = today.add(Duration(days: DateTime.sunday - today.weekday));
  final last = settings.lastDay(now);
  final lastDay = sunday.isBefore(last) ? sunday : last;
  final times = await MasterTime.loadAll(db, ids, now);
  return {
    for (final MapEntry(key: id, value: time) in times.entries)
      if (time.windows(now, settings, lastDay: lastDay).free.isNotEmpty) id,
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
    // На паузе заявок нет ни на какой день, поэтому и окон тоже.
    final paused = await pausedUntil(db, master, now);
    return json(
      await slotsJson(
        db,
        master,
        now,
        paused: paused,
        isClosed: await isBlocked(db, master, now),
      ),
    );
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
    final moved = await db.runTx((tx) async {
      // Запись к этому мастеру берёт ту же строку: пока меняем дни,
      // новая заявка на них не появится.
      await lockMaster(tx, user);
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
      // Заявки без ответа на закрытое время: подбираем им другое.
      return refreshRequests(tx, user, await Settings.load(tx), now);
    });
    return json({...await _loadSchedule(db, user, now), 'moved': moved});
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

/// Расписание для экрана мастера.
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
  final booked = await db.rows('''
    SELECT DISTINCT day::date::text AS day FROM busy_times
    -- Отрезок может идти через несколько дней.
    CROSS JOIN LATERAL generate_series(
      (starts_at AT TIME ZONE 'Asia/Tashkent')::date,
      ((ends_at - interval '1 second') AT TIME ZONE 'Asia/Tashkent')::date,
      interval '1 day') AS day
    WHERE master_id = @id AND day::date >= @from::date
    ORDER BY day
    ''', values);
  final waiting = await db.rows(
    'SELECT starts_at, count(*)::int AS count FROM bookings '
    "WHERE master_id = @id AND status = 'pending' AND NOT holds "
    'GROUP BY starts_at ORDER BY starts_at',
    {'id': master},
  );
  final time = await MasterTime.load(db, master, now);
  final (:free, :busy) = time.windows(now, settings);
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
    // Эти дни выходными не сделать: там уже есть принятые записи.
    'bookedDays': [for (final row in booked) row['day'] as String],
    // Заявки без ответа. Закрыть это время можно, им подберут другое.
    'waiting': [
      for (final row in waiting)
        if (row['starts_at'] case final DateTime start)
          {
            'day': dayText(dayOf(start)),
            'hour': hourOf(start),
            'count': row['count'],
          },
    ],
    // Дни, где заняты все окна, на которые ещё можно было записаться.
    'fullDays': [
      for (final day in busy.keys)
        if (!free.containsKey(day)) dayText(day),
    ],
  };
}
