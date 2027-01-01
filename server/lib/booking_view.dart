import 'booking_times.dart';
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

// Что приложение видит о записи: одна запись, список, месяц и история.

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
    (SELECT $workJson FROM works WHERE id = b.work_id
      AND (hidden_at IS NULL OR s.side = 'master')) AS work,
    (SELECT kind FROM rating_events WHERE booking_id = b.id
      AND kind IN ('on_time', 'late')) AS arrival,
    (SELECT jsonb_build_object('reason', reason, 'winner', winner)
      FROM disputes WHERE booking_id = b.id) AS dispute,
    -- Спрятанный сотрудником отзыв видит только тот, кто его оставил.
    (SELECT $reviewJson FROM reviews r WHERE r.booking_id = b.id
      AND (r.hidden_at IS NULL OR s.side = 'client')) AS review,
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

/// Записи человека с условием [tail], готовые для приложения.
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
    markOptions(row, time, settings, now);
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

/// Одна запись. Чужая: notFound.
Future<Row> loadBooking(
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

/// Действующие записи.
const _open = "('pending', 'moving', 'accepted', 'working')";

/// Все действующие записи и последние закрытые за месяц, по 20 с каждой
/// стороны: иначе заявки к мастеру вытеснили бы его собственные.
Future<List<Row>> loadBookings(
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

/// Записи за [month] с одной стороны и до каких дней листать календарь.
Future<Row> loadMonth(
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

/// Закрытые записи страницей, сначала новые. [before]: после какой продолжать.
Future<Row> loadHistory(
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
