import 'package:postgres/postgres.dart';

import 'db.dart';
import 'http.dart';
import 'moves.dart';
import 'payments.dart';
import 'schedule.dart';

/// Смета работы и дополнения к ней: что мастер насчитал, на что согласился
/// клиент и какое время это займёт.
///
/// Версия сметы не меняется, правка это новая строка в `estimates`. Время
/// мастера занимает только согласованная: сначала на время оплаты (`held`),
/// потом совсем.

/// Одна версия сметы (`number` 0) или дополнения.
class Estimate {
  Estimate(this._row);

  final Row _row;

  int get id => _row['id'] as int;
  int get number => _row['number'] as int;
  int get version => _row['version'] as int;
  String get status => _row['status'] as String;
  int get minutes => _row['minutes'] as int;
  int get labor => _row['labor'] as int;
  int get materials => _row['materials'] as int;
  int get total => labor + materials;

  /// Смета. false: дополнение к ней.
  bool get isMain => number == 0;
  bool get isApproved => status == 'approved';

  /// Её сейчас обсуждают.
  bool get isOpen => status == 'offered' || status == 'change';

  /// До какого времени ждём ответа.
  DateTime get answerBy => DateTime.parse(_row['answerBy'] as String);

  /// Окна, которые выбрал сам мастер. null: время считает сервер.
  late final chosen = (_row['chosen'] as List?)?.cast<String>().toSet();

  /// На какое время согласились.
  late final List<TimeRange> times = [
    for (final time in (_row['times'] as List? ?? const []).cast<Row>())
      (
        start: DateTime.parse(time['startsAt'] as String),
        end: DateTime.parse(time['endsAt'] as String),
      ),
  ];

  /// В [draft] то же самое: форму отправили второй раз.
  bool isSame(Draft draft) =>
      draft.pricing == _row['pricing'] &&
      draft.minutes == minutes &&
      draft.hourPrice == _row['hourPrice'] &&
      draft.labor == labor &&
      draft.materials == materials &&
      draft.note == _row['note'] &&
      _sameList(draft.works, _row['works'] as List) &&
      _sameList(draft.chosen?.toList() ?? const [], [...?chosen]) &&
      (draft.chosen == null) == (chosen == null);

  static bool _sameList(List<Object?> a, List<Object?> b) =>
      a.length == b.length &&
      [for (final (index, item) in a.indexed) item == b[index]].every((x) => x);
}

/// Все сметы одной записи. В [row] нужны колонки из [estimateColumns]
/// и `starts_at`, `ends_at`, `status` записи.
class Estimates {
  Estimates(this.row, this._settings);

  final Row row;
  final Settings _settings;

  /// По порядку номеров и версий.
  late final all = [
    for (final item in (row['work_estimates'] as List? ?? const []).cast<Row>())
      Estimate(item),
  ];

  bool get isEmpty => all.isEmpty;

  /// Согласованные и оплаченные: смета, потом дополнения.
  late final approved = [
    for (final item in all)
      if (item.isApproved) item,
  ];

  /// Согласованная смета. null, если её ещё нет.
  Estimate? get main => approved.firstOrNull;
  late final Estimate? open = all.where((item) => item.isOpen).firstOrNull;

  /// Номер следующей версии: правят открытую, иначе начинают новое.
  int get nextNumber =>
      open?.number ?? (main == null ? 0 : (all.last.number + 1));

  /// Какой по счёту будет следующая правка того, что обсуждают.
  int get nextVersion =>
      all
          .where((item) => item.number == nextNumber)
          .fold(0, (last, item) => item.version > last ? item.version : last) +
      1;

  /// Сколько раз мастер ещё может исправить то, что обсуждают.
  int get versionsLeft => _left('estimates_max', nextVersion - 1);

  /// Сколько ещё дополнений можно начать. Открытое уже посчитано.
  int get extrasLeft => _left(
    'extras_max',
    {
      for (final item in all)
        if (!item.isMain) item.number,
    }.length,
  );

  /// Сколько осталось от предела из `settings`, не меньше нуля.
  int _left(String key, int used) {
    final left = _settings[key] - used;
    return left < 0 ? 0 : left;
  }

  /// Когда по смете закончится работа, вместе с дополнениями.
  DateTime? get endsAt {
    DateTime? last;
    for (final item in approved) {
      for (final time in item.times) {
        if (last == null || time.end.isAfter(last)) last = time.end;
      }
    }
    return last;
  }

  /// Когда сервер сам остановит деньги, если мастер так и не закончит.
  DateTime? get stopsAt =>
      endsAt?.add(Duration(days: _settings['unfinished_days']));

  /// Считает время открытой сметы заново: пока клиент думал, прошёл час
  /// или окно занял другой. Если по нему что-то занимают, вызывать под
  /// `lockMaster`.
  void addOpenTime(MasterTime time, DateTime now) {
    final item = open;
    if (item == null) return;
    row['open_time'] = planWork(
      time,
      row,
      from: startFrom(now),
      minutes: item.minutes,
      chosen: item.chosen,
    );
  }

  /// С какого момента считать время: смету с сейчас, дополнение с конца
  /// согласованного.
  DateTime startFrom(DateTime now) {
    final end = endsAt;
    return end != null && end.isAfter(now) ? end : now;
  }

  /// Время открытой сметы, если согласиться сейчас. Добавляет [addOpenTime].
  WorkTime? get openTime => row['open_time'] as WorkTime?;

  /// Время, которое предлагает открытая смета, уже занял другой клиент.
  bool get isTimeLost => openTime != null && !openTime!.isOk;

  /// `estimate` в JSON записи. [canStart]: мастер может составить смету.
  Row? toJson(
    String side,
    DateTime now, {
    required List<Row> payments,
    required bool canStart,
  }) {
    if (isEmpty && !canStart) return null;
    final isMaster = side == 'master';
    final isWorking = row['status'] == 'working';
    final plan = openTime;
    final latest = <int, Estimate>{for (final item in all) item.number: item};
    final shown = {for (final item in latest.values) item.id};

    Row one(Estimate item) {
      final payment = payments
          .where((payment) => payment['estimateId'] == item.id)
          .lastOrNull;
      final status = payment?['status'];
      final fee = (item.labor * _settings['fee_bps'] + 5000) ~/ 10000;
      final times = item.isOpen && plan != null ? plan.times : item.times;
      return {
        for (final MapEntry(:key, :value) in item._row.entries)
          if (key != 'chosen') key: value,
        'kind': item.isMain ? 'main' : 'extra',
        'total': item.total,
        // Идёт списание: пока оно не кончится, ничего сделать нельзя.
        'paying': status == 'charging',
        'answerBy': item.isOpen ? item._row['answerBy'] : null,
        'timeOk': item.isOpen ? plan?.isOk ?? true : null,
        'suggested': isMaster && item.isOpen && plan != null && !plan.isOk
            ? plan.suggestedJson
            : null,
        'times': timesJson(times),
        'endsAt': times.lastOrNull?.end,
        'payment': paymentJson(payment, side),
        if (isMaster) ...{
          'fee': payment?['fee'] ?? fee,
          'payout': item.total - (payment?['fee'] as int? ?? fee),
        },
      };
    }

    final end = endsAt;
    return {
      'main': switch (latest[0]) {
        null => null,
        final item => one(item),
      },
      'extras': [
        for (final item in latest.values)
          if (!item.isMain) one(item),
      ],
      // Прошлые версии, по порядку.
      'history': [
        for (final item in all)
          if (!shown.contains(item.id)) one(item),
      ],
      'openId': open?.id,
      // Чей ответ ждём. Время занял кто-то другой: снова мастера.
      'turn': switch (open) {
        null => null,
        Estimate(status: 'change') => 'master',
        _ when isTimeLost => 'master',
        _ => 'client',
      },
      'versionsLeft': isWorking ? versionsLeft : 0,
      'extrasLeft': isWorking && main != null ? extrasLeft : 0,
      // Всё согласованное вместе. null: ещё ни на чём не сошлись.
      'approved': main == null
          ? null
          : {
              'labor': approved.fold(0, (sum, item) => sum + item.labor),
              'materials': approved.fold(
                0,
                (sum, item) => sum + item.materials,
              ),
              'total': approved.fold(0, (sum, item) => sum + item.total),
              'minutes': approved.fold(0, (sum, item) => sum + item.minutes),
              'times': timesJson(
                merge([for (final item in approved) ...item.times]),
              ),
              'endsAt': end,
            },
      // Время по смете вышло, а мастер не закончил. Когда остановим деньги.
      'unfinished': isWorking && end != null && !now.isBefore(end),
      'stopsAt': isWorking ? stopsAt : null,
      // Для формы мастера. hourPrice: его цена за час из анкеты.
      'limits': isWorking && isMaster
          ? {'hourPrice': row['master_hour_price'], ..._limits()}
          : null,
    };
  }

  /// Пределы для формы сметы.
  Row _limits() => {
    'minHourPrice': _settings['hour_price_min'],
    'maxHourPrice': _settings['hour_price_max'],
    'minTotal':
        _settings[nextNumber == 0 ? 'work_price_min' : 'extra_price_min'],
    'maxTotal':
        _settings['work_price_max'] -
        approved.fold(0, (sum, item) => sum + item.total),
    'stepMinutes': _settings['estimate_step_minutes'],
    'maxMinutes': _settings['estimate_max_minutes'],
    'maxWorks': _maxWorks,
  };
}

/// Сколько пунктов может быть в списке работ.
const _maxWorks = 20;

/// Смета, которую прислал мастер, уже посчитанная.
class Draft {
  Draft._({
    required this.pricing,
    required this.minutes,
    required this.hourPrice,
    required this.labor,
    required this.materials,
    required this.works,
    required this.note,
    required this.chosen,
  });

  final String pricing;
  final int minutes;
  final int? hourPrice;
  final int labor;
  final int materials;
  final List<String> works;
  final String note;
  final Set<String>? chosen;

  int get total => labor + materials;

  /// Читает и считает. [isPreview]: человек ещё заполняет форму, список
  /// работ может быть пустым. [profilePrice]: цена за час из анкеты.
  factory Draft.read(
    Map<String, dynamic> body,
    Estimates estimates,
    Settings settings, {
    required int? profilePrice,
    bool isPreview = false,
  }) {
    final isMain = estimates.nextNumber == 0;
    final pricing = body.oneOf('pricing', const {'hourly', 'fixed'});
    final minutes = body['minutes'] == null && !isMain
        ? 0
        : body.integer('minutes');
    final materials = body['materials'] == null ? 0 : body.integer('materials');
    final step = settings['estimate_step_minutes'];
    final longest = settings['estimate_max_minutes'];
    if (minutes % step != 0 || minutes > longest || isMain && minutes == 0) {
      throw ApiError(409, 'estimateTime', {'step': step, 'max': longest});
    }
    int? hourPrice;
    final int labor;
    if (pricing == 'hourly') {
      hourPrice = body['hourPrice'] == null
          ? profilePrice ?? 0
          : body.integer('hourPrice');
      checkHourPrice(hourPrice, settings);
      // До целого сума, половина вверх.
      labor = (hourPrice * minutes + 30) ~/ 60;
    } else {
      labor = body['labor'] == null && !isMain ? 0 : body.integer('labor');
    }
    final limits = estimates._limits();
    final (min, max) = (limits['minTotal'] as int, limits['maxTotal'] as int);
    final total = labor + materials;
    if (total < min || total > max || isMain && labor == 0) {
      throw ApiError(409, 'workPrice', {'min': min, 'max': max});
    }
    final works = [
      for (final work in body.texts('works', maxCount: _maxWorks))
        if (work.trim().isNotEmpty) work.trim(),
    ];
    if (works.isEmpty && !isPreview) throw ApiError.badRequest;
    return Draft._(
      pricing: pricing,
      minutes: minutes,
      hourPrice: hourPrice,
      labor: labor,
      materials: materials,
      works: works,
      note: body.text('note', max: 500, required: false),
      chosen: minutes == 0 ? null : _readWindows(body['times']),
    );
  }
}

/// Цена за час в пределах из `settings`.
void checkHourPrice(int price, Settings settings) {
  final min = settings['hour_price_min'];
  final max = settings['hour_price_max'];
  if (price < min || price > max) {
    throw ApiError(409, 'hourPrice', {'min': min, 'max': max});
  }
}

/// `[{"day": "2027-01-06", "hours": [9, 12]}]`, как свободные окна.
Set<String>? _readWindows(Object? value) {
  if (value == null) return null;
  if (value is! List || value.isEmpty || value.length > 200) {
    throw ApiError.badRequest;
  }
  final windows = <DateTime>[];
  for (final item in value) {
    if (item is! Map<String, dynamic>) throw ApiError.badRequest;
    final day = parseDay(item['day']);
    final hours = item['hours'];
    if (hours is! List || !hours.every(windowHours.contains)) {
      throw ApiError.badRequest;
    }
    windows.addAll([for (final hour in hours) timeAt(day, hour as int)]);
  }
  windows.sort();
  return {for (final start in windows) _windowKey(start)};
}

/// Окно строкой: «2027-01-12 9».
String _windowKey(DateTime start) =>
    '${dayText(dayOf(start))} ${hourOf(start)}';

// ---------- Время ----------

/// Какое время займёт работа. [isBlocked]: на пути принятая запись другого
/// клиента. [missing]: скольких минут не хватает в выбранных окнах.
class WorkTime {
  WorkTime(this.times, {required this.isBlocked, required this.missing});

  final List<TimeRange> times;
  final bool isBlocked;
  final int missing;

  /// Время для этой работы есть.
  bool get isOk => !isBlocked;

  /// Окна, которые подойдут вместо занятых. Прислать обратно в `times`.
  List<Row> get suggestedJson {
    final days = <String, List<int>>{};
    for (final (:start, :end) in times) {
      for (final hour in windowHours) {
        for (
          var day = dayOf(start);
          !day.isAfter(dayOf(end));
          day = day.add(const Duration(days: 1))
        ) {
          final window = windowAt(day, hour);
          if (window.start.isBefore(end) && window.end.isAfter(start)) {
            (days[dayText(day)] ??= []).add(hour);
          }
        }
      }
    }
    return [
      for (final MapEntry(key: day, value: hours) in days.entries)
        {'day': day, 'hours': hours},
    ];
  }
}

/// Раскладывает [minutes] работы по окнам мастера, начиная с [from], но не
/// раньше начала визита. Время самого визита своё, дальше только рабочие
/// и свободные окна. С [chosen] сначала те, что выбрал мастер.
///
/// [time] читать под `lockMaster`, если по ответу что-то занимают.
WorkTime planWork(
  MasterTime time,
  Row booking, {
  required DateTime from,
  required int minutes,
  Set<String>? chosen,
}) {
  final starts = booking['starts_at'] as DateTime;
  final ends = booking['ends_at'] as DateTime;
  final others = time.without(booking['id'] as int);
  final begin = from.isBefore(starts) ? starts : from;
  final lastChosen = chosen == null
      ? null
      : ([...chosen]..sort(_compareKeys)).last;
  var left = Duration(minutes: minutes);
  var missing = 0;
  var isBlocked = false;
  final times = <TimeRange>[];
  final lastDay = dayOf(begin).add(const Duration(days: 366));
  for (
    var day = dayOf(begin);
    left > Duration.zero && !day.isAfter(lastDay);
    day = day.add(const Duration(days: 1))
  ) {
    for (final hour in windowHours) {
      if (left <= Duration.zero) break;
      final window = windowAt(day, hour);
      if (!window.end.isAfter(begin)) continue;
      final start = window.start.isBefore(begin) ? begin : window.start;
      final isVisit =
          !window.start.isBefore(starts) && window.start.isBefore(ends);
      final key = _windowKey(window.start);
      final isPast = lastChosen != null && _compareKeys(key, lastChosen) > 0;
      if (!isVisit) {
        if (chosen != null && !isPast && !chosen.contains(key)) continue;
        if (!time.works(day, hour)) {
          // Мастер выбрал нерабочее окно: пусть выберет другое.
          if (chosen?.contains(key) ?? false) isBlocked = true;
          continue;
        }
      }
      final room = window.end.difference(start);
      final take = room < left ? room : left;
      final part = (start: start, end: start.add(take));
      if (others.isBusy(part)) {
        isBlocked = true;
        continue;
      }
      if (isPast && !isVisit) missing += take.inMinutes;
      times.add(part);
      left -= take;
    }
  }
  return WorkTime(
    merge(times),
    isBlocked: isBlocked || left > Duration.zero,
    missing: missing,
  );
}

/// Порядок окон из [_windowKey]: сначала день, потом час.
int _compareKeys(String a, String b) {
  final day = a.substring(0, 10).compareTo(b.substring(0, 10));
  return day != 0
      ? day
      : int.parse(a.substring(11)) - int.parse(b.substring(11));
}

/// Склеивает отрезки, которые идут подряд.
List<TimeRange> merge(List<TimeRange> times) {
  final sorted = [...times]..sort((a, b) => a.start.compareTo(b.start));
  final result = <TimeRange>[];
  for (final time in sorted) {
    final last = result.lastOrNull;
    if (last != null && !time.start.isAfter(last.end)) {
      result.last = (
        start: last.start,
        end: time.end.isAfter(last.end) ? time.end : last.end,
      );
    } else {
      result.add(time);
    }
  }
  return result;
}

/// Время работы для приложения.
List<Row> timesJson(List<TimeRange> times) => [
  for (final (:start, :end) in times) {'startsAt': start, 'endsAt': end},
];

/// Держит время сметы, пока идёт списание. Вызывать под `lockMaster`.
Future<void> holdWork(
  Session tx,
  int booking,
  int master,
  int estimate,
  List<TimeRange> times,
) async {
  // Прошлое списание могло не пройти: время считаем заново.
  await releaseWork(tx, estimate);
  final own = [
    for (final row in await tx.rows(
      'SELECT starts_at, ends_at FROM busy_times WHERE booking_id = @id',
      {'id': booking},
    ))
      (start: row['starts_at'] as DateTime, end: row['ends_at'] as DateTime),
  ];
  for (final time in times) {
    await tx.rows(
      'INSERT INTO estimate_times (estimate_id, starts_at, ends_at) '
      'VALUES (@id, @start::timestamptz, @end::timestamptz)',
      {'id': estimate, 'start': time.start, 'end': time.end},
    );
    // Своё уже занято: вписываем только то, чего ещё нет.
    for (final part in _subtract(time, own)) {
      await tx.rows(
        'INSERT INTO busy_times (booking_id, master_id, kind, starts_at, '
        "ends_at, held, estimate_id) VALUES (@booking, @master, 'work', "
        '@start::timestamptz, @end::timestamptz, true, @estimate)',
        {
          'booking': booking,
          'master': master,
          'start': part.start,
          'end': part.end,
          'estimate': estimate,
        },
      );
    }
  }
}

/// Что остаётся от [time], если убрать [taken].
List<TimeRange> _subtract(TimeRange time, List<TimeRange> taken) {
  var parts = [time];
  for (final own in taken) {
    parts = [
      for (final part in parts)
        if (!own.start.isBefore(part.end) || !own.end.isAfter(part.start))
          part
        else ...[
          if (own.start.isAfter(part.start))
            (start: part.start, end: own.start),
          if (own.end.isBefore(part.end)) (start: own.end, end: part.end),
        ],
    ];
  }
  return parts;
}

/// Списание не прошло: время снова свободно.
Future<void> releaseWork(Session tx, int estimate) async {
  await tx.rows('DELETE FROM busy_times WHERE estimate_id = @id', {
    'id': estimate,
  });
  await tx.rows('DELETE FROM estimate_times WHERE estimate_id = @id', {
    'id': estimate,
  });
}

/// Деньги пришли: смета согласована, время точно за мастером и клиентом,
/// остальным заявкам подбираем другое. Под `lockMaster`.
Future<void> approveEstimate(
  Session tx,
  int booking,
  int master,
  int estimate,
  DateTime now,
) async {
  final row = await tx.row(
    "UPDATE estimates SET status = 'approved', answered_at = @now::timestamptz "
    'WHERE id = @id RETURNING number',
    {'id': estimate, 'now': now},
  );
  await tx.rows('UPDATE busy_times SET held = false WHERE estimate_id = @id', {
    'id': estimate,
  });
  if (row!['number'] == 0) await _shortenVisit(tx, booking);
  await refreshRequests(tx, master, await Settings.load(tx), now);
}

/// Мастер брал под работу несколько окон, а по смете она короче: лишние
/// окна снова свободны. Первое остаётся всегда.
Future<void> _shortenVisit(Session tx, int booking) => tx.rows(
  '''
  UPDATE bookings b SET ends_at = x.ends_at FROM (
    SELECT b.id, b.starts_at + interval '3 hours' * greatest(1, ceil(
      extract(epoch FROM max(t.ends_at) - b.starts_at) / 10800)::int) AS ends_at
    FROM bookings b
    LEFT JOIN estimates e ON e.booking_id = b.id AND e.status = 'approved'
    LEFT JOIN LATERAL (SELECT least(t.ends_at, b.ends_at) AS ends_at
      FROM estimate_times t
      WHERE t.estimate_id = e.id AND t.starts_at < b.ends_at) t ON true
    WHERE b.id = @id GROUP BY b.id
  ) x WHERE b.id = x.id AND x.ends_at < b.ends_at
  ''',
  {'id': booking},
);

// ---------- Сроки ----------

/// Срок в часах, который не кончается ночью: тогда переносим на утро.
DateTime dayDeadline(DateTime from, int hours, Settings settings) {
  final at = from.add(Duration(hours: hours));
  final opens = settings['respond_from'];
  final closes = settings['respond_to'];
  if (opens >= closes) return at;
  final hour = hourOf(at);
  if (hour >= opens && hour < closes) return at;
  final day = hour >= closes
      ? dayOf(at).add(const Duration(days: 1))
      : dayOf(at);
  return timeAt(
    day,
    opens,
  ).add(Duration(minutes: settings['accept_morning_minutes']));
}

/// Сроки сметы и работы по ней. Возвращает, сколько их было.
///
/// - Клиент не ответил на смету или мастер не прислал новую: визит закрыт
///   без оплаты работы, на надёжность это не влияет. У дополнения тихо
///   действует прежняя смета.
/// - Работу никто не принял до `accept_by`: принята сама.
/// - Время по смете давно вышло, а мастер не закончил: деньги ждут решения.
///   Сами ему они не уйдут.
Future<int> closeEstimates(Pool<void> db, DateTime now) async {
  final accepted = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings
      WHERE status = 'done' AND accept_by <= @now::timestamptz
        AND work_accepted_at IS NULL
      ORDER BY id FOR UPDATE
    ), old AS (
      UPDATE bookings b SET work_accepted_at = b.accept_by,
        work_accepted_by = 'auto'
      FROM due WHERE b.id = due.id
      RETURNING b.id, b.accept_by AS at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'work_accepted', 'system', at FROM old
    ), release AS (
      UPDATE payments p SET status = 'released', tried_at = NULL,
        settled_at = old.at
      FROM old WHERE p.booking_id = old.id AND p.kind = 'work'
        AND p.status = 'paid'
      RETURNING old.id, old.at
    ), release_journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT DISTINCT id, 'work_released', 'system', at FROM release
    )
    SELECT id FROM old
    ''',
    {'now': now},
  );

  const notCharging = '''
    NOT EXISTS (SELECT 1 FROM payments p WHERE p.booking_id = b.id
      AND p.kind = 'work' AND p.status = 'charging')''';
  const silent = '''
    FROM estimates e JOIN bookings b ON b.id = e.booking_id
    WHERE e.status IN ('offered', 'change')
      AND e.answer_by <= @now::timestamptz AND $notCharging''';
  const unfinished =
      '''
    FROM bookings b
    CROSS JOIN LATERAL (SELECT coalesce(max(t.ends_at), b.ends_at)
        + make_interval(days => setting('unfinished_days')) AS at
      FROM estimates e JOIN estimate_times t ON t.estimate_id = e.id
      WHERE e.booking_id = b.id AND e.status = 'approved') x
    WHERE b.status = 'working' AND x.at <= @now::timestamptz AND $notCharging
      AND EXISTS (SELECT 1 FROM payments p WHERE p.booking_id = b.id
        AND p.kind = 'work' AND p.status = 'paid')''';
  var count = accepted.length;
  for (final found in [
    ...await db.rows('SELECT b.id, b.master_id $silent', {'now': now}),
    ...await db.rows('SELECT b.id, b.master_id $unfinished', {'now': now}),
  ]) {
    final id = found['id'] as int;
    final values = {'id': id, 'now': now};
    await db.runTx((tx) async {
      await lockMaster(tx, found['master_id'] as int, booking: id);
      // Пока ждали замок, могли ответить: смотрим ещё раз.
      final late = await tx.row(
        'SELECT e.id, e.number, e.answer_by, b.status $silent AND b.id = @id',
        values,
      );
      if (late != null) {
        final at = late['answer_by'] as DateTime;
        await tx.rows(
          "UPDATE estimates SET status = 'expired' WHERE id = @id",
          {'id': late['id']},
        );
        await logBooking(tx, id, 'estimate_expired', 'system', at);
        if (late['number'] == 0 && late['status'] == 'working') {
          await closeVisit(tx, id, 'estimateExpired');
        }
        count++;
      }
      final stuck = await tx.row(
        'SELECT x.at $unfinished AND b.id = @id',
        values,
      );
      if (stuck != null) {
        await openProblem(
          tx,
          id,
          reason: '',
          by: 'system',
          at: stuck['at'] as DateTime,
        );
        count++;
      }
    });
  }
  return count;
}

/// Сошлись на том, что работы не будет: визит закрыт, за работу не платят.
/// Плата за проезд остаётся мастеру, он приехал.
Future<void> closeVisit(Session tx, int booking, String reason) => tx.rows(
  "UPDATE bookings SET status = 'closed', closed_reason = @reason "
  'WHERE id = @id',
  {'id': booking, 'reason': reason},
);

/// С работой что-то не так: деньги за неё ждут решения вручную, и сама она
/// уже не примется. [by]: `client` или `system`.
Future<void> openProblem(
  Session tx,
  int booking, {
  required String reason,
  required String by,
  required DateTime at,
}) async {
  await tx.rows(
    'INSERT INTO work_problems (booking_id, reason, opened_by, created_at) '
    'VALUES (@id, @reason, @by, @at::timestamptz)',
    {'id': booking, 'reason': reason, 'by': by, 'at': at},
  );
  await tx.rows('UPDATE bookings SET accept_by = NULL WHERE id = @id', {
    'id': booking,
  });
  await cancelOpen(tx, booking);
  await logBooking(tx, booking, 'work_problem', by, at);
  await movePayment(tx, booking, 'disputed', at, kind: PaymentKind.work);
}

/// Обсуждать больше нечего.
Future<void> cancelOpen(Session tx, int booking) => tx.rows(
  "UPDATE estimates SET status = 'cancelled' "
  "WHERE booking_id = @id AND status IN ('offered', 'change')",
  {'id': booking},
);

/// Колонка для [Estimates]. В запросе запись называется `b`.
const estimateColumns = '''
  (SELECT jsonb_agg(jsonb_build_object('id', e.id, 'number', e.number,
      'version', e.version, 'status', e.status, 'pricing', e.pricing,
      'minutes', e.minutes, 'hourPrice', e.hour_price, 'labor', e.labor,
      'materials', e.materials, 'works', e.works, 'note', e.note,
      'chosen', e.chosen, 'at', e.at, 'answerBy', e.answer_by,
      'answer', e.answer, 'answeredAt', e.answered_at,
      'times', (SELECT jsonb_agg(jsonb_build_object('startsAt', t.starts_at,
          'endsAt', t.ends_at) ORDER BY t.starts_at)
        FROM estimate_times t WHERE t.estimate_id = e.id))
      ORDER BY e.number, e.version)
    FROM estimates e WHERE e.booking_id = b.id) AS work_estimates''';
