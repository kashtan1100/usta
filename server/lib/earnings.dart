import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'deadlines.dart';
import 'db.dart';
import 'http.dart';
import 'payments.dart';
import 'schedule.dart';

/// Сколько мастер заработал через сервис. Выплат на карту пока нет: деньги
/// только отмечены как его.
void addEarningsRoutes(Router router, Pool<void> db, Clock clock) {
  /// Итог и записи с деньгами, сначала новые. `before`: `next` из прошлого
  /// ответа. Вернули клиенту: запись в списке есть, в итоге её нет.
  router.get('/me/earnings', (Request request) async {
    final user = await requireMaster(request, db);
    await closeOverdue(db, clock());
    final settings = await Settings.load(db);
    final sums = {
      for (final row in await db.rows(
        '''
        SELECT p.status = 'released' AS earned,
          sum(p.amount - p.back_labor - p.back_materials)::bigint AS amount,
          coalesce(sum(p.amount - p.materials - p.back_labor)
            FILTER (WHERE p.kind = 'work'), 0)::bigint AS labor,
          sum(p.materials - p.back_materials)::bigint AS materials,
          coalesce(sum(p.amount - p.back_labor)
            FILTER (WHERE p.kind = 'travel'), 0)::bigint AS travel,
          sum(p.kept_fee)::bigint AS fee
        FROM payments p JOIN bookings b ON b.id = p.booking_id
        WHERE b.master_id = @id AND p.status IN ('paid', 'disputed', 'released')
        GROUP BY 1
        ''',
        {'id': user},
      ))
        row['earned'] as bool: row,
    };
    Row sum(bool earned) {
      int of(String key) => sums[earned]?[key] as int? ?? 0;
      return {
        // Заплатили клиенты, возвращённое уже вычтено.
        'amount': of('amount'),
        'labor': of('labor'),
        'materials': of('materials'),
        'travel': of('travel'),
        'fee': of('fee'),
        'payout': of('amount') - of('fee'),
      };
    }

    final rows = await db.rows(
      '''
      SELECT b.id AS "bookingId", b.status, b.starts_at AS "startsAt", b.task,
        c.name AS "clientName",
        ${lastPayment(PaymentKind.travel)} AS travel,
        $workPayments, b.accept_by, b.ends_at,
        (SELECT max(t.ends_at) FROM estimates e
          JOIN estimate_times t ON t.estimate_id = e.id
          WHERE e.booking_id = b.id AND e.status = 'approved') AS work_ends_at
      FROM bookings b JOIN users c ON c.id = b.client_id
      WHERE b.master_id = @id AND EXISTS (SELECT 1 FROM payments
          WHERE booking_id = b.id AND paid_at IS NOT NULL)
        AND (@before::bigint IS NULL OR (b.starts_at, b.id) <
          (SELECT starts_at, id FROM bookings WHERE id = @before::bigint))
      ORDER BY b.starts_at DESC, b.id DESC LIMIT ${pageSize + 1}
      ''',
      {'id': user, 'before': queryId(request, 'before')},
    );
    return json({
      'earned': sum(true),
      'waiting': sum(false),
      'feeBps': settings['fee_bps'],
      // Вывести деньги пока нельзя, экран обязан это сказать.
      'canWithdraw': false,
      ...page([
        for (final row in rows)
          {
            for (final MapEntry(:key, :value) in row.entries)
              if (!key.contains('_')) key: value,
            'travel': _paid(row['travel'] as Row?),
            'work': _paid(_work(row)),
            'waiting': _waiting(row),
          },
      ], (row) => row['bookingId'] as int),
    });
  });
}

/// Все оплаты работы одной записи вместе.
Row? _work(Row row) =>
    sumPayments((row['work_payments'] as List? ?? const []).cast<Row>());

/// Ещё не списали или не прошло: это не заработок.
Row? _paid(Row? payment) =>
    payment?['paidAt'] == null ? null : paymentJson(payment, 'master');

/// Почему деньги за эту запись ещё не у мастера и до какого времени. null:
/// ждать нечего.
///
/// - `visit`: мастер ещё не приехал. `dispute`: спор о неявке.
/// - `working`: работа идёт, `until` это конец времени по смете.
/// - `acceptance`: клиент принимает, молчит: примется само в `until`.
/// - `problem`: клиент сообщил о проблеме или мастер не закончил, решают.
Row? _waiting(Row row) {
  final work = _work(row)?['status'];
  final travel = (row['travel'] as Row?)?['status'];
  final (reason, until) = switch ((work, travel)) {
    ('disputed', _) => ('problem', null),
    ('paid', _) when row['accept_by'] != null => (
      'acceptance',
      row['accept_by'],
    ),
    ('paid', _) => ('working', row['work_ends_at'] ?? row['ends_at']),
    (_, 'disputed') => ('dispute', null),
    (_, 'paid') => ('visit', row['startsAt']),
    _ => (null, null),
  };
  return reason == null ? null : {'reason': reason, 'until': until};
}
