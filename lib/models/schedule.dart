// День здесь это `DateTime.utc(год, месяц, число)`: просто число
// в календаре Ташкента, без времени.

/// Окна записи: час начала, каждое по три часа.
const windowHours = [9, 12, 15, 18];

/// 9 → «9–12»
String windowLabel(int hour) => '$hour–${hour + 3}';

/// «9–12», а если работа долгая, «9–15».
String rangeLabel(DateTime starts, DateTime ends) =>
    '${toTashkent(starts).hour}–${toTashkent(ends).hour}';

/// В Узбекистане часы не переводят, поэтому сдвиг всегда один.
const _tashkent = Duration(hours: 5);

/// Часы и число в Ташкенте, где бы ни был телефон. Только для показа.
DateTime toTashkent(DateTime time) => time.toUtc().add(_tashkent);

/// День по Ташкенту, без времени.
DateTime dayOf(DateTime time) {
  final local = toTashkent(time);
  return DateTime.utc(local.year, local.month, local.day);
}

/// Когда начинается окно [hour] в этот [day].
DateTime windowStart(DateTime day, int hour) =>
    day.add(Duration(hours: hour)).subtract(_tashkent);

/// Окна по порядку: день и час начала.
List<(DateTime, int)> sortedWindows(Iterable<(DateTime, int)> windows) =>
    windows.toList()..sort(
      (a, b) => windowStart(a.$1, a.$2).compareTo(windowStart(b.$1, b.$2)),
    );

/// Часы окон коротко: «9–21», а с перерывом «9–12, 15–21». [hours] по порядку.
String hoursLabel(List<int> hours) {
  final parts = <String>[];
  for (var i = 0; i < hours.length; i++) {
    final first = hours[i];
    while (i + 1 < hours.length && hours[i + 1] == hours[i] + 3) {
      i++;
    }
    parts.add('$first–${hours[i] + 3}');
  }
  return parts.join(', ');
}

/// Делит окна на группы: дни подряд с одинаковыми часами вместе.
/// [windows] по порядку.
List<List<(DateTime, int)>> windowGroups(List<(DateTime, int)> windows) {
  final days = <DateTime, List<int>>{};
  for (final (day, hour) in windows) {
    (days[day] ??= []).add(hour);
  }
  final groups = <List<(DateTime, int)>>[];
  DateTime? last;
  for (final MapEntry(key: day, value: hours) in days.entries) {
    final isNext =
        last != null &&
        day.difference(last).inDays == 1 &&
        hoursLabel(days[last]!) == hoursLabel(hours);
    if (!isNext) groups.add([]);
    groups.last.addAll([for (final hour in hours) (day, hour)]);
    last = day;
  }
  return groups;
}

/// Свободное время мастера.
class FreeSlots {
  const FreeSlots({
    required this.from,
    required this.to,
    required this.days,
    required this._answerBy,
    this.busy = const {},
    this.wanted = const {},
    this.pausedUntil,
    this.spareMax = 0,
  });

  /// Сколько запасных времён можно отметить. 0: сервер их ещё не знает.
  final int spareMax;

  /// Мастер не берёт новые заявки до этого времени, свободных окон нет.
  final DateTime? pausedUntil;

  /// Первый и последний день, на которые открыта запись.
  final DateTime from;
  final DateTime to;

  /// Часы начала свободных окон. Дней без них здесь нет.
  final Map<DateTime, List<int>> days;

  /// Часы начала занятых окон. Окна, которого нет ни здесь, ни в [days],
  /// просто не бывает: выходной, прошло или записываться уже поздно.
  final Map<DateTime, List<int>> busy;

  /// Сколько клиентов уже просят это окно. Свободным оно от этого
  /// быть не перестаёт.
  final Map<(DateTime, int), int> wanted;
  final DateTime _answerBy;

  bool isFree(DateTime? day, int? hour) => days[day]?.contains(hour) ?? false;
  bool isBusy(DateTime? day, int? hour) => busy[day]?.contains(hour) ?? false;

  /// Все рабочие окна этого дня заняты.
  bool isFull(DateTime day) => busy.containsKey(day) && !days.containsKey(day);

  /// Заняты все дни, на которые открыта запись.
  bool get isAllBusy => days.isEmpty && busy.isNotEmpty;

  /// Свободное окно [hour] и свободные сразу за ним: столько может занять
  /// одна работа.
  List<int> freeFrom(DateTime day, int hour) => [
    for (var next = hour; isFree(day, next); next += 3) next,
  ];

  /// До какого времени ответит мастер, если отправить заявку сейчас.
  DateTime answerBy(DateTime day, int hour) {
    final start = windowStart(day, hour);
    return _answerBy.isBefore(start) ? _answerBy : start;
  }
}

/// Расписание вошедшего мастера.
class MasterSchedule {
  const MasterSchedule({
    required this.from,
    required this.to,
    required this.hours,
    required this.daysOff,
    this.busyDays = const {},
    this.fullDays = const {},
    this.waiting = const {},
    this.moved = 0,
  });

  final DateTime from;
  final DateTime to;

  /// Рабочие окна, семь наборов с понедельника.
  final List<Set<int>> hours;
  final Set<DateTime> daysOff;

  /// Дни с принятыми записями, выходными их не сделать.
  final Set<DateTime> busyDays;

  /// Дни, в которых заняты все рабочие окна.
  final Set<DateTime> fullDays;

  /// Сколько заявок без ответа на каждое окно.
  final Map<(DateTime, int), int> waiting;

  /// Скольким заявкам после сохранения подбирают другое время.
  final int moved;

  /// Сколько заявок без ответа попадает в закрытое время.
  int get waitingClosed {
    var count = 0;
    waiting.forEach((window, waiting) {
      final (day, hour) = window;
      if (daysOff.contains(day) || !hours[day.weekday - 1].contains(hour)) {
        count += waiting;
      }
    });
    return count;
  }

  bool isWorking(DateTime day) => hours[day.weekday - 1].isNotEmpty;

  /// То же расписание, где в этот день недели такие рабочие окна.
  MasterSchedule setHours(int weekday, Set<int> windows) => _copy(
    hours: [
      for (final (index, day) in hours.indexed)
        index == weekday - 1 ? windows : day,
    ],
  );

  /// То же расписание, где этот день стал выходным или рабочим.
  MasterSchedule toggleDayOff(DateTime day) =>
      _copy(daysOff: _toggle(daysOff, day));

  MasterSchedule _copy({List<Set<int>>? hours, Set<DateTime>? daysOff}) =>
      MasterSchedule(
        from: from,
        to: to,
        hours: hours ?? this.hours,
        daysOff: daysOff ?? this.daysOff,
        busyDays: busyDays,
        fullDays: fullDays,
        waiting: waiting,
      );

  static Set<T> _toggle<T>(Set<T> set, T value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};
}
