import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'bookings.dart';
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
        SELECT p.status = 'released' AS earned, sum(p.amount)::bigint AS amount,
          sum(p.fee)::bigint AS fee
        FROM payments p JOIN bookings b ON b.id = p.booking_id
        WHERE b.master_id = @id AND p.status IN ('paid', 'disputed', 'released')
        GROUP BY 1
        ''',
        {'id': user},
      ))
        row['earned'] as bool: row,
    };
    Row sum(bool earned) {
      final amount = sums[earned]?['amount'] as int? ?? 0;
      final fee = sums[earned]?['fee'] as int? ?? 0;
      return {'amount': amount, 'fee': fee, 'payout': amount - fee};
    }

    final rows = await db.rows(
      '''
      SELECT b.id AS "bookingId", b.status, b.starts_at AS "startsAt", b.task,
        c.name AS "clientName",
        ${lastPayment(PaymentKind.travel)} AS travel,
        ${lastPayment(PaymentKind.work)} AS work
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
            ...row,
            for (final kind in PaymentKind.values)
              kind.name: switch (row[kind.name]) {
                // Ещё не списали или не прошло: это не заработок.
                final Row payment when payment['paidAt'] != null => paymentJson(
                  payment,
                  'master',
                ),
                _ => null,
              },
          },
      ], (row) => row['bookingId'] as int),
    });
  });
}
