import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';
import 'payments.dart';
import 'schedule.dart';
import 'staff.dart';

/// Заказы глазами сотрудника: вся история, деньги и что с ними можно сделать.
///
/// Кода прихода, точного адреса и телефонов здесь нет.
void addStaffBookingRoutes(
  Router router,
  Pool<void> db,
  Payments payments,
  Clock clock,
) {
  router.get('/staff/bookings/<id|[0-9]+>', (Request request, String id) async {
    final staff = await requireStaff(request, db);
    return json(await staffBooking(db, payments, staff, pathId(id), clock()));
  });
}

/// Участник заказа [column] записи `b`: `client_id` или `master_id`.
String personJson(String column) =>
    '''
  (SELECT jsonb_build_object('id', u.id, 'avatar', u.avatar,
      'name', ${column == 'master_id' ? 'm.full_name' : 'u.name'},
      'blocked', current_block(u.id, @now::timestamptz) IS NOT NULL)
    FROM users u LEFT JOIN masters m ON m.id = u.id WHERE u.id = b.$column)''';

/// Кто из сотрудников [column] это сделал.
String staffName(String column) =>
    "(SELECT jsonb_build_object('id', user_id, 'name', name) "
    'FROM staff WHERE user_id = $column)';

const _card = '''
  SELECT b.id, b.status, b.task, b.photos, b.client_id, b.master_id,
    b.created_at AS "createdAt", b.starts_at AS "startsAt",
    b.ends_at AS "endsAt", b.arrived_at AS "arrivedAt",
    b.finished_at AS "finishedAt", b.accept_by AS "acceptBy",
    b.work_accepted_at AS "acceptedAt", b.work_accepted_by AS "acceptedBy",
    b.closed_reason AS "closedReason", b.code_attempts AS "wrongCodes",
    NOT b.reliability_void AS "reliabilityCounted",
    rough_point(b.lat, b.lng) AS area,
    (SELECT jsonb_build_object('id', id, 'title', title) FROM works
      WHERE id = b.work_id) AS work,
    (SELECT jsonb_agg(jsonb_build_object('kind', kind, 'actor', actor,
        'at', at) ORDER BY at, id)
      FROM booking_events WHERE booking_id = b.id) AS events,
    jsonb_build_object('level', b.travel_level, 'distanceKm', b.travel_km,
      'price', b.travel_price, 'offers', coalesce((
        SELECT jsonb_agg(jsonb_build_object('side', side, 'price', price,
          'at', at) ORDER BY id)
        FROM travel_offers WHERE booking_id = b.id), '[]')) AS travel,
    coalesce((SELECT jsonb_agg(jsonb_build_object('side', side,
        'price', price, 'materials', materials, 'accepted', accepted,
        'at', at) ORDER BY id)
      FROM work_offers WHERE booking_id = b.id), '[]') AS "workOffers",
    coalesce((SELECT jsonb_agg(jsonb_build_object('id', e.id,
        'number', e.number, 'version', e.version, 'status', e.status,
        'pricing', e.pricing, 'minutes', e.minutes, 'hourPrice', e.hour_price,
        'labor', e.labor, 'materials', e.materials, 'works', e.works,
        'note', e.note, 'answer', e.answer, 'at', e.at,
        'answeredAt', e.answered_at) ORDER BY e.number, e.version)
      FROM estimates e WHERE e.booking_id = b.id), '[]') AS estimates,
    (SELECT jsonb_build_object('reason', reason, 'winner', winner,
        'at', created_at, 'resolvedAt', resolved_at)
      FROM disputes WHERE booking_id = b.id) AS dispute,
    (SELECT jsonb_build_object('reason', reason, 'openedBy', opened_by,
        'winner', winner, 'at', created_at, 'resolvedAt', resolved_at)
      FROM work_problems WHERE booking_id = b.id) AS "workProblem",
    (SELECT jsonb_build_object('stars', stars, 'text', text, 'tags', tags,
        'photos', photos, 'at', created_at, 'hidden', hidden_at IS NOT NULL)
      FROM reviews WHERE booking_id = b.id) AS review,
    coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'kind', kind,
        'voided', voided_at IS NOT NULL, 'at', at) ORDER BY id)
      FROM rating_events WHERE booking_id = b.id), '[]') AS "ratingEvents",
    coalesce((SELECT jsonb_agg(jsonb_build_object('kind', kind,
        'paymentId', payment_id, 'labor', labor, 'materials', materials,
        'reason', reason, 'at', at, 'by', __BY__) ORDER BY r.id)
      FROM staff_refunds r WHERE booking_id = b.id), '[]') AS decisions
  FROM bookings b WHERE b.id = @id''';

/// Один заказ целиком. Свой сотруднику не показываем: `ownCase`.
Future<Row> staffBooking(
  Session db,
  Payments payments,
  Staff staff,
  int id,
  DateTime now,
) async {
  final sql = _card
      .replaceFirst('__BY__', staffName('r.staff_id'))
      .replaceFirst(
        '  FROM bookings b WHERE b.id = @id',
        ', ${personJson('client_id')} AS client, '
            '${personJson('master_id')} AS master '
            'FROM bookings b WHERE b.id = @id',
      );
  final row = await db.row(sql, {'id': id, 'now': now});
  if (row == null) throw ApiError.notFound;
  checkNotOwn(staff, [row['client_id'] as int, row['master_id'] as int]);
  final money = await _payments(db, payments, id);
  final log = await loadStaffLog(
    db,
    where: 'booking_id = @booking',
    values: {'booking': id},
  );
  int disputed(String kind, String part) => [
    for (final payment in money)
      if (payment['kind'] == kind && payment['status'] == 'disputed')
        payment[part] as int,
  ].fold(0, (sum, value) => sum + value);
  return {
    for (final MapEntry(:key, :value) in row.entries)
      if (!key.contains('_')) key: value,
    'payments': money,
    // Сколько сейчас на кону.
    'dispute': switch (row['dispute']) {
      final Row dispute => {...dispute, 'amount': disputed('travel', 'amount')},
      _ => null,
    },
    'workProblem': switch (row['workProblem']) {
      final Row problem => {
        ...problem,
        'labor': disputed('work', 'labor'),
        'materials': disputed('work', 'materials'),
      },
      _ => null,
    },
    // Сколько ещё может вернуть по этому заказу этот сотрудник.
    // null: предела нет.
    'refundLeft': await refundLeft(db, staff, id, now),
    'actions': _actions(row, money),
    'log': log['items'],
  };
}

/// Что сейчас можно сделать с деньгами и записью. Пределы сюда не входят.
List<String> _actions(Row row, List<Row> money) {
  bool has(String kind, String status) => money.any(
    (payment) => payment['kind'] == kind && payment['status'] == status,
  );
  final status = row['status'] as String;
  bool isOpen(Object? dispute) => dispute is Row && dispute['winner'] == null;
  return [
    if (const {'pending', 'moving', 'accepted'}.contains(status) &&
        !has('travel', 'charging'))
      'cancel',
    if (const {'working', 'done'}.contains(status) &&
        row['workProblem'] == null &&
        has('work', 'paid') &&
        !has('work', 'charging'))
      'hold',
    if (money.any((payment) => payment['canRefund'] != null)) 'refund',
    if (isOpen(row['dispute'])) 'resolveNoShow',
    if (isOpen(row['workProblem'])) 'resolveWork',
  ];
}

/// Все попытки оплаты заказа. У проезда материалов нет, вся сумма в `labor`.
///
/// `returned…`: сколько вернули или возвращают клиенту. `canRefund`: сколько
/// ещё можно вернуть вручную, null: сейчас нельзя. `refunds`: возвраты частей
/// и ушли ли они уже.
Future<List<Row>> _payments(Session db, Payments payments, int booking) async {
  final rows = await db.rows(
    '''
    SELECT p.id, p.kind, p.estimate_id AS "estimateId", p.status, p.amount,
      p.amount - p.materials AS labor, p.materials,
      CASE WHEN p.status IN ('refunding', 'refunded')
        THEN p.amount - p.materials ELSE p.back_labor END AS "returnedLabor",
      CASE WHEN p.status IN ('refunding', 'refunded')
        THEN p.materials ELSE p.back_materials END AS "returnedMaterials",
      CASE WHEN p.status IN ('failed', 'refunding', 'refunded') THEN 0
        ELSE p.kept_fee END AS fee,
      p.provider, p.created_at AS "createdAt", p.paid_at AS "paidAt",
      p.settled_at AS "settledAt",
      p.provider = '${TestPayments.testName}' AS "isTest",
      coalesce((SELECT jsonb_agg(jsonb_build_object('amount', amount,
          'status', status, 'at', created_at, 'settledAt', settled_at)
          ORDER BY id)
        FROM refunds WHERE payment_id = p.id), '[]') AS refunds
    FROM payments p WHERE p.booking_id = @id ORDER BY p.id
    ''',
    {'id': booking},
  );
  return [
    for (final row in rows)
      {
        for (final MapEntry(:key, :value) in row.entries)
          if (key != 'provider') key: value,
        'canRefund':
            row['status'] == 'released' &&
                row['provider'] == payments.provider?.name
            ? {
                'labor': (row['labor'] as int) - (row['returnedLabor'] as int),
                'materials':
                    (row['materials'] as int) -
                    (row['returnedMaterials'] as int),
              }
            : null,
      },
  ];
}

/// Сколько сотрудник ещё может вернуть по заказу [booking]. null: предела нет,
/// это админ.
///
/// За заказ считаем решения всех модераторов вместе, споры тоже: большой
/// возврат не разбить на части и не поделить на двоих. За сутки только свои.
Future<int?> refundLeft(
  Session db,
  Staff staff,
  int booking,
  DateTime now,
) async {
  if (staff.role == StaffRole.admin) return null;
  final settings = await Settings.load(db);
  final row = await db.row(
    '''
    SELECT coalesce(sum(labor + materials)
        FILTER (WHERE booking_id = @booking), 0)::bigint AS booking,
      coalesce(sum(labor + materials) FILTER (WHERE staff_id = @staff
        AND at > @since::timestamptz), 0)::bigint AS day
    FROM staff_refunds WHERE staff_role = 'moderator'
      AND (booking_id = @booking OR staff_id = @staff)
    ''',
    {
      'booking': booking,
      'staff': staff.id,
      'since': now.subtract(const Duration(days: 1)),
    },
  );
  final left = settings['moderator_refund_max'] - (row!['booking'] as int);
  final day = settings['moderator_refund_day_max'] - (row['day'] as int);
  return (left < day ? left : day).clamp(0, 1 << 52);
}
