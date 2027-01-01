import 'package:postgres/postgres.dart';

import 'db.dart';
import 'http.dart';
import 'schedule.dart';
import 'visits.dart';

// Время записи: свободно ли оно и что с запасными. Общее для новых заявок,
// действий и ответов приложению.

/// Последнее слово о времени всегда за базой: `busy_times_no_overlap`
/// и `bookings_one_request`. null, если ошибка о другом.
ApiError? timeError(ServerException error) => switch (error) {
  ServerException(code: '23P01') => const ApiError(409, 'slotTaken'),
  ServerException(code: '23505', constraintName: 'bookings_one_request') =>
    const ApiError(409, 'alreadyBooked'),
  _ => null,
};

/// Можно ли на это время записаться: рабочее, свободное, не слишком скоро
/// и не слишком далеко.
bool isOpen(
  MasterTime time,
  TimeRange range,
  Settings settings,
  DateTime now,
) =>
    time.isFree(range, from: now.add(settings.lead)) &&
    !dayOf(range.start).isAfter(settings.lastDay(now));

/// Отметить запасным можно только свободное. [known] уже были в списке: их
/// могли занять потом, это не ошибка.
void checkSpares(
  List<TimeRange> spares,
  MasterTime time,
  Settings settings,
  DateTime now, {
  bool Function(DateTime start)? known,
}) {
  for (final spare in spares) {
    if (known?.call(spare.start) ?? false) continue;
    if (!isOpen(time, spare, settings, now)) {
      throw const ApiError(409, 'spareTaken');
    }
  }
}

/// Отмечает, какие варианты мастера ещё свободны, и читает их время.
void markOptions(Row row, MasterTime time, Settings settings, DateTime now) {
  row['move_options'] = [
    for (final option in (row['move_options'] as List? ?? const []).cast<Row>())
      {
        'id': option['id'],
        for (final key in ['startsAt', 'endsAt', 'arriveAt'])
          key: option[key] == null
              ? null
              : DateTime.parse(option[key] as String),
        'free': isOpen(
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
Future<void> dropSpare(Session tx, int id, DateTime start) => tx.rows(
  'DELETE FROM spare_times WHERE booking_id = @id '
  'AND starts_at = @start::timestamptz',
  {'id': id, 'start': start},
);

/// В запросе то же окно, на котором запись стоит сейчас.
bool isSameTime(Visit visit, Map<String, dynamic> body) =>
    body['day'] == dayText(dayOf(visit.starts)) &&
    body['hours'] is List &&
    (body['hours'] as List).firstOrNull == hourOf(visit.starts);
