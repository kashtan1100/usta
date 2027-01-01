import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'blocks.dart';
import 'db.dart';
import 'estimates.dart';
import 'http.dart';
import 'moves.dart';
import 'payments.dart';
import 'schedule.dart';
import 'staff.dart';
import 'staff_bookings.dart';

/// Споры, возвраты, отмена заказа и остановка денег.
///
/// Каждое решение это одна транзакция под замком сотрудника, мастера и записи:
/// деньги, строка в `staff_refunds` и журнал появляются вместе. К провайдеру
/// обращаемся после неё, `Payments` доделает и после обрыва.
///
/// Выплат мастеру на карту пока нет, `released` только отмечает деньги его.
/// Поэтому возврат после этого уменьшает его заработок. Появятся выплаты:
/// вычитать возвращённое перед ними, а уже ушедшее записывать долгом.
void addStaffMoneyRoutes(
  Router router,
  Pool<void> db,
  Payments payments,
  Clock clock,
) {
  /// Очередь: `kind` это `noShow` или `work`, `state` это `open` или `closed`.
  /// Открытые: сначала те, кто ждёт дольше. Решённые: сначала новые.
  router.get('/staff/disputes', (Request request) async {
    final staff = await requireStaff(request, db);
    final query = request.url.queryParameters;
    return json(
      await _disputes(
        db,
        staff,
        isWork: query.oneOf('kind', const {'noShow', 'work'}) == 'work',
        isOpen: query['state'] == null
            ? true
            : query.oneOf('state', const {'open', 'closed'}) == 'open',
        before: queryId(request, 'before'),
        now: clock(),
      ),
    );
  });

  /// Общий ход: замки, [change], деньги и заказ целиком в ответ.
  void action(
    String path,
    Future<int> Function(Request request, String id) bookingOf,
    Future<void> Function(_Decision decision, Row body, int id) change,
  ) => router.post(path, (Request request, String id) async {
    final staff = await requireStaff(request, db);
    final body = await readJson(request);
    final reason = readReason(body);
    final booking = await bookingOf(request, id);
    final now = clock();
    await db.runTx((tx) async {
      await change(
        await _Decision.open(tx, payments, staff, booking, reason, now),
        body,
        pathId(id),
      );
    });
    await payments.settle(db, booking: booking);
    return json(await staffBooking(db, payments, staff, booking, clock()));
  });

  Future<int> own(Request request, String id) async => pathId(id);

  const booking = '/staff/bookings/<id|[0-9]+>';
  action('$booking/resolve-no-show', own, (decision, body, _) async {
    await decision.resolveNoShow(
      body.oneOf('winner', const {'master', 'client'}),
    );
  });
  action('$booking/resolve-work', own, (decision, body, _) async {
    await decision.resolveWork(
      labor: body.integer('laborBack'),
      materials: body.integer('materialsBack'),
      total: body.integer('total'),
    );
  });
  action('$booking/cancel', own, (decision, body, _) async {
    await decision.cancel(
      body['travelTo'] == null
          ? 'client'
          : body.oneOf('travelTo', const {'master', 'client'}),
    );
  });
  action('$booking/hold', own, (decision, body, _) => decision.hold());
  action(
    '/staff/payments/<id|[0-9]+>/refund',
    (request, id) async {
      final row = await db.row(
        'SELECT booking_id FROM payments WHERE id = @id',
        {'id': pathId(id)},
      );
      return row?['booking_id'] as int? ?? (throw ApiError.notFound);
    },
    (decision, body, payment) => decision.refund(
      payment,
      key: body.text('key', max: 64),
      labor: body.integer('labor'),
      materials: body.integer('materials'),
      left: body.integer('left'),
    ),
  );
}

/// Одно решение сотрудника по заказу. Замки уже взяты.
class _Decision {
  _Decision._(
    this._tx,
    this._payments,
    this._staff,
    this._row,
    this._reason,
    this._now,
  );

  /// Порядок замков как везде: сотрудник, мастер, записи, потом платёж.
  static Future<_Decision> open(
    Session tx,
    Payments payments,
    Staff staff,
    int booking,
    String reason,
    DateTime now,
  ) async {
    staff = await lockStaff(tx, staff);
    final found = await tx.row(
      'SELECT client_id, master_id FROM bookings WHERE id = @id',
      {'id': booking},
    );
    if (found == null) throw ApiError.notFound;
    final master = found['master_id'] as int;
    checkNotOwn(staff, [found['client_id'] as int, master]);
    await lockMaster(tx, master, booking: booking);
    final row = await tx.row(
      'SELECT id, status, closed_reason FROM bookings WHERE id = @id',
      {'id': booking},
    );
    return _Decision._(tx, payments, staff, row!, reason, now);
  }

  final Session _tx;
  final Payments _payments;
  final Staff _staff;
  final Row _row;
  final String _reason;
  final DateTime _now;

  int get _id => _row['id'] as int;
  String get _status => _row['status'] as String;

  /// Сколько денег записи в состоянии [status]: за работу и за материалы.
  Future<({int labor, int materials, int count})> _sum(
    String kind,
    String status,
  ) async {
    final row = await _tx.row(
      '''
      SELECT coalesce(sum(amount - materials), 0)::bigint AS labor,
        coalesce(sum(materials), 0)::bigint AS materials,
        count(*)::int AS count
      FROM payments WHERE booking_id = @id AND kind = @kind AND status = @status
      ''',
      {'id': _id, 'kind': kind, 'status': status},
    );
    return (
      labor: row!['labor'] as int,
      materials: row['materials'] as int,
      count: row['count'] as int,
    );
  }

  /// Записывает решение: сколько вернуть клиенту, и проверяет предел.
  /// Звать до самого возврата. Нули: деньги остались у мастера.
  Future<void> _save(
    String kind, {
    int labor = 0,
    int materials = 0,
    String? key,
    int? payment,
  }) async {
    final left = await refundLeft(_tx, _staff, _id, _now);
    if (left != null && labor + materials > left) {
      throw ApiError(409, 'refundLimit', {'max': left});
    }
    final saved = await _tx.row(
      '''
      INSERT INTO staff_refunds (kind, key, booking_id, payment_id, labor,
        materials, staff_id, staff_role, reason, at)
      VALUES (@kind, @key, @booking, @payment::bigint, @labor, @materials,
        @staff, @role, @reason, @now::timestamptz)
      ON CONFLICT (key) DO NOTHING RETURNING id
      ''',
      {
        'kind': kind,
        'key': key,
        'booking': _id,
        'payment': payment,
        'labor': labor,
        'materials': materials,
        'staff': _staff.id,
        'role': _staff.role.name,
        'reason': _reason,
        'now': _now,
      },
    );
    if (saved == null) throw const ApiError(409, 'keyUsed');
  }

  Future<void> _log(
    String action, {
    Object? before,
    Object? after,
    int? payment,
  }) => logStaff(
    _tx,
    _staff,
    action: action,
    target: payment == null ? 'booking' : 'payment',
    targetId: payment ?? _id,
    bookingId: _id,
    before: before,
    after: after,
    reason: _reason,
    at: _now,
  );

  /// Спор о неявке. Прав [winner], ему и плата за проезд. Такое же решение
  /// ещё раз ничего не меняет.
  Future<void> resolveNoShow(String winner) async {
    final dispute = await _tx.row(
      'SELECT winner FROM disputes WHERE booking_id = @id FOR UPDATE',
      {'id': _id},
    );
    if (dispute == null) throw ApiError.notFound;
    if (dispute['winner'] == winner) return;
    if (dispute['winner'] != null) throw const ApiError(409, 'disputeResolved');
    final travel = (await _sum('travel', 'disputed')).labor;
    await _save('noShow', labor: winner == 'client' ? travel : 0);
    await _tx.rows('SELECT resolve_dispute(@id::bigint, @winner)::text', {
      'id': _id,
      'winner': winner,
    });
    await _log(
      'booking.resolveNoShow',
      after: {'winner': winner, 'travel': travel},
    );
    // Мастеру пора на паузу: её начнёт `watchOverdue`.
  }

  /// Проблема с работой: сколько вернуть клиенту из спорных [total].
  Future<void> resolveWork({
    required int labor,
    required int materials,
    required int total,
  }) async {
    final problem = await _tx.row(
      'SELECT winner FROM work_problems WHERE booking_id = @id FOR UPDATE',
      {'id': _id},
    );
    if (problem == null) throw ApiError.notFound;
    if (problem['winner'] != null) {
      final same = await _tx.row(
        "SELECT 1 AS yes FROM staff_refunds WHERE booking_id = @id "
        "AND kind = 'work' AND labor = @labor AND materials = @materials",
        {'id': _id, 'labor': labor, 'materials': materials},
      );
      if (same != null) return;
      throw const ApiError(409, 'disputeResolved');
    }
    final sum = await _sum('work', 'disputed');
    if (sum.labor + sum.materials != total) {
      throw ApiError(409, 'refundChanged', {'left': sum.labor + sum.materials});
    }
    _checkParts(labor, materials, sum.labor, sum.materials);
    await _save('work', labor: labor, materials: materials);
    await _tx.rows(
      'SELECT resolve_work_problem(@id::bigint, @labor::int, '
      '@materials::int)::text',
      {'id': _id, 'labor': labor, 'materials': materials},
    );
    await _log(
      'booking.resolveWork',
      before: {'labor': sum.labor, 'materials': sum.materials},
      after: {'laborBack': labor, 'materialsBack': materials},
    );
  }

  void _checkParts(int labor, int materials, int laborLeft, int materialsLeft) {
    if (labor > laborLeft || materials > materialsLeft) {
      throw ApiError(409, 'refundTooMuch', {
        'labor': laborLeft,
        'materials': materialsLeft,
      });
    }
  }

  /// Возврат денег, которые уже достались мастеру: часть или весь остаток.
  ///
  /// [key] от приложения: повтор с ним второй раз не вернёт. [left]: сколько
  /// можно было вернуть, когда сотрудник смотрел на экран. Кто-то вернул
  /// раньше: `refundChanged`.
  Future<void> refund(
    int payment, {
    required String key,
    required int labor,
    required int materials,
    required int left,
  }) async {
    final old = await _tx.row(
      'SELECT payment_id, labor, materials, staff_id FROM staff_refunds '
      'WHERE key = @key',
      {'key': key},
    );
    if (old != null) {
      final isSame =
          old['payment_id'] == payment &&
          old['labor'] == labor &&
          old['materials'] == materials &&
          old['staff_id'] == _staff.id;
      if (isSame) return;
      throw const ApiError(409, 'keyUsed');
    }
    final row = await _tx.row(
      'SELECT status, provider, amount - materials - back_labor AS labor, '
      'materials - back_materials AS materials '
      'FROM payments WHERE id = @id FOR UPDATE',
      {'id': payment},
    );
    if (row!['status'] != 'released') {
      throw const ApiError(409, 'refundNotReady');
    }
    // Вернуть может только тот, кто списал.
    if (row['provider'] != _payments.provider?.name) {
      throw const ApiError(409, 'paymentUnavailable');
    }
    if (labor + materials == 0) throw ApiError.badRequest;
    final laborLeft = row['labor'] as int;
    final materialsLeft = row['materials'] as int;
    if (laborLeft + materialsLeft != left) {
      throw ApiError(409, 'refundChanged', {'left': laborLeft + materialsLeft});
    }
    _checkParts(labor, materials, laborLeft, materialsLeft);
    await _save(
      'refund',
      labor: labor,
      materials: materials,
      key: key,
      payment: payment,
    );
    await _tx.rows(
      'SELECT refund_payment(@id::bigint, @labor::int, @materials::int, '
      '@now::timestamptz)::text',
      {'id': payment, 'labor': labor, 'materials': materials, 'now': _now},
    );
    await _log(
      'payment.refund',
      payment: payment,
      before: {'labor': laborLeft, 'materials': materialsLeft},
      after: {'laborBack': labor, 'materialsBack': materials},
    );
  }

  /// Отменяет заказ, по которому мастер ещё не начал работать, без последствий
  /// для рейтинга и надёжности. [travelTo]: кому списанная плата за проезд.
  Future<void> cancel(String travelTo) async {
    if (_status == 'cancelled' && _row['closed_reason'] == 'service') {
      // Повтор. Но отправить деньги другому он уже не может.
      final other = await _sum(
        'travel',
        travelTo == 'master' ? 'refunding' : 'released',
      );
      final back = await _sum('travel', 'refunded');
      if (other.count == 0 && (travelTo == 'client' || back.count == 0)) return;
      throw const ApiError(409, 'bookingChanged');
    }
    if (!const {'pending', 'moving', 'accepted'}.contains(_status)) {
      throw const ApiError(409, 'bookingChanged');
    }
    if ((await _sum('travel', 'charging')).count > 0) {
      throw const ApiError(409, 'paymentBusy');
    }
    final travel = await _sum('travel', 'paid');
    if (travelTo == 'master' && travel.count == 0) {
      throw const ApiError(409, 'bookingChanged');
    }
    await _save('cancel', labor: travelTo == 'client' ? travel.labor : 0);
    await cancelByStaff(_tx, _id, _now, travelTo: travelTo);
    await _log(
      'booking.cancel',
      before: {'status': _status},
      after: {
        'status': 'cancelled',
        if (travel.count > 0) ...{'travel': travel.labor, 'travelTo': travelTo},
      },
    );
  }

  /// Останавливает деньги за работу: сами мастеру они уже не уйдут, дальше
  /// решать через [resolveWork].
  Future<void> hold() async {
    final problem = await _tx.row(
      'SELECT winner, opened_by FROM work_problems WHERE booking_id = @id',
      {'id': _id},
    );
    if (problem != null) {
      // Деньги уже остановлены, кем бы то ни было.
      if (problem['winner'] == null) return;
      throw const ApiError(409, 'bookingChanged');
    }
    if ((await _sum('work', 'charging')).count > 0) {
      throw const ApiError(409, 'paymentBusy');
    }
    final paid = await _sum('work', 'paid');
    if (paid.count == 0 || !const {'working', 'done'}.contains(_status)) {
      throw const ApiError(409, 'bookingChanged');
    }
    await openProblem(_tx, _id, reason: '', by: 'staff', at: _now);
    await _log(
      'booking.hold',
      after: {'labor': paid.labor, 'materials': paid.materials},
    );
  }
}

/// Страница очереди споров. Свои дела видно, но без подробностей: [Staff]
/// в них участник.
Future<Row> _disputes(
  Session db,
  Staff staff, {
  required bool isWork,
  required bool isOpen,
  required int? before,
  required DateTime now,
}) async {
  final table = isWork ? 'work_problems' : 'disputes';
  final at = isOpen ? 'created_at' : 'resolved_at';
  final (order, sign) = isOpen ? ('ASC', '>') : ('DESC', '<');
  final rows = await db.rows(
    '''
    SELECT b.id AS "bookingId", b.status, b.task, b.starts_at AS "startsAt",
      ${personJson('client_id')} AS client, ${personJson('master_id')} AS master,
      CASE WHEN o.own THEN NULL ELSE d.reason END AS reason,
      ${isWork ? 'd.opened_by' : "'master'"} AS "openedBy",
      d.winner, d.created_at AS at, d.resolved_at AS "resolvedAt", o.own,
      coalesce((SELECT sum(amount)::bigint FROM payments
        WHERE booking_id = b.id AND kind = '${isWork ? 'work' : 'travel'}'
          AND status = 'disputed'), 0) AS amount
    FROM $table d JOIN bookings b ON b.id = d.booking_id
    CROSS JOIN LATERAL (SELECT @staff::bigint IN (b.client_id, b.master_id)
      AS own) o
    WHERE d.winner IS ${isOpen ? '' : 'NOT '}NULL
      AND (@before::bigint IS NULL OR (d.$at, d.booking_id) $sign
        (SELECT $at, booking_id FROM $table WHERE booking_id = @before::bigint))
    ORDER BY d.$at $order, d.booking_id $order LIMIT ${pageSize + 1}
    ''',
    {'staff': staff.id, 'before': before, 'now': now},
  );
  return page(rows, (row) => row['bookingId'] as int);
}
