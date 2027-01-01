import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'calls.dart';
import 'db.dart';
import 'estimates.dart';
import 'http.dart';
import 'payments.dart';
import 'schedule.dart';
import 'staff.dart';

/// Блокировка человека и что при этом происходит с его записями и деньгами.
/// Сам запрет проверяет `requireUser`.

/// Заблокированному нельзя ни написать, ни позвонить, ни отправить заявку.
/// За что и до какого времени, собеседнику не говорим.
Future<void> checkReachable(Session db, int person, DateTime now) async {
  if (await isBlocked(db, person, now)) {
    throw const ApiError(409, 'personBlocked');
  }
}

/// Заблокирован ли человек сейчас.
Future<bool> isBlocked(Session db, int person, DateTime now) async {
  final row = await db.row(
    'SELECT current_block(@id, @now::timestamptz) IS NOT NULL AS blocked',
    {'id': person, 'now': now},
  );
  return row!['blocked'] as bool;
}

/// Самый долгий срок в днях, дольше только бессрочно.
const _maxDays = 3650;

/// Адреса блокировки: что будет, заблокировать, снять.
void addBlockRoutes(
  Router router,
  Pool<void> db,
  Payments payments,
  Calls calls,
  Clock clock,
) {
  /// Что станет с записями. `days` нет: бессрочно. Ничего не меняет.
  router.get('/staff/users/<id|[0-9]+>/block-preview', (
    Request request,
    String id,
  ) async {
    final staff = await requireStaff(request, db);
    final user = pathId(id);
    checkNotOwn(staff, [user]);
    final days = queryId(request, 'days');
    if (days != null && (days < 1 || days > _maxDays)) {
      throw ApiError.badRequest;
    }
    final now = clock();
    return json(
      _planJson(
        await _plan(
          db,
          user,
          until: days == null ? null : now.add(Duration(days: days)),
          now: now,
        ),
      ),
    );
  });

  router.post('/staff/users/<id|[0-9]+>/block', (
    Request request,
    String id,
  ) async {
    final staff = await requireStaff(request, db);
    final body = await readJson(request);
    final user = pathId(id);
    final plan = await _block(
      db,
      staff,
      user,
      days: body['days'] == null
          ? null
          : body.integer('days', min: 1, max: _maxDays),
      reason: readReason(body),
      note: body.text('note', max: 1000, required: false),
      now: clock(),
    );
    // Сохранено: теперь обрываем разговор и открытые соединения.
    await calls.drop(user);
    for (final row in plan.cancelled) {
      await payments.settle(db, booking: row['id'] as int);
    }
    return json(_planJson(plan));
  });

  router.post('/staff/users/<id|[0-9]+>/unblock', (
    Request request,
    String id,
  ) async {
    final staff = await requireStaff(request, db);
    final reason = readReason(await readJson(request));
    await _unblock(db, staff, pathId(id), reason: reason, now: clock());
    return json({'ok': true});
  });
}

/// Записи человека и что с ними сделает блокировка.
///
/// - [cancelled]: заявки без ответа и принятые, которые начнутся до её конца.
///   Отменяем без последствий для обоих, плату за проезд возвращаем.
/// - [frozen]: клиент заплатил, но ещё не принял работу. Возразить он
///   не сможет, поэтому деньги ждут решения сотрудника.
/// - [hands]: время визита уже началось, а что там было, неизвестно. Решает
///   сотрудник.
/// - [kept]: остальные действующие, с ними ничего не делаем.
typedef BlockPlan = ({
  List<Row> cancelled,
  List<Row> frozen,
  List<Row> hands,
  List<Row> kept,
});

Future<BlockPlan> _plan(
  Session db,
  int user, {
  required DateTime? until,
  required DateTime now,
}) async {
  final rows = await db.rows(
    '''
    SELECT b.id, b.status, b.task, b.starts_at AS "startsAt",
      CASE WHEN b.client_id = @id THEN 'client' ELSE 'master' END AS side,
      CASE WHEN b.client_id = @id THEN m.full_name ELSE c.name END AS peer,
      coalesce((SELECT sum(amount)::bigint FROM payments WHERE booking_id = b.id
        AND kind = 'travel' AND status = 'paid'), 0) AS travel,
      coalesce((SELECT sum(amount)::bigint FROM payments WHERE booking_id = b.id
        AND kind = 'work' AND status = 'paid'), 0) AS work,
      EXISTS (SELECT 1 FROM payments WHERE booking_id = b.id AND kind = 'work'
        AND status = 'charging') AS charging
    FROM bookings b
    JOIN masters m ON m.id = b.master_id
    JOIN users c ON c.id = b.client_id
    WHERE (b.client_id = @id OR b.master_id = @id)
      AND (b.status IN ('pending', 'moving', 'accepted', 'working')
        OR b.status = 'done' AND b.work_accepted_at IS NULL AND EXISTS (
          SELECT 1 FROM payments WHERE booking_id = b.id AND kind = 'work'
            AND status = 'paid'))
    ORDER BY b.id
    ''',
    {'id': user},
  );
  final BlockPlan plan = (cancelled: [], frozen: [], hands: [], kept: []);
  for (final row in rows) {
    final start = row['startsAt'] as DateTime;
    final list = switch (row['status']) {
      'pending' || 'moving' => plan.cancelled,
      'accepted' when !start.isAfter(now) => plan.hands,
      'accepted' when until == null || start.isBefore(until) => plan.cancelled,
      'working' || 'done'
          when row['side'] == 'client' &&
              row['work'] as int > 0 &&
              !(row['charging'] as bool) =>
        plan.frozen,
      _ => plan.kept,
    };
    list.add(row);
  }
  return plan;
}

Row _planJson(BlockPlan plan) {
  List<Row> list(List<Row> rows) => [
    for (final row in rows)
      {
        for (final MapEntry(:key, :value) in row.entries)
          if (key != 'charging') key: value,
      },
  ];
  return {
    'cancelled': list(plan.cancelled),
    'frozen': list(plan.frozen),
    'needHands': list(plan.hands),
    'kept': list(plan.kept),
  };
}

/// Прежняя блокировка остаётся в истории, новая её заменяет.
Future<BlockPlan> _block(
  Pool<void> db,
  Staff staff,
  int user, {
  required int? days,
  required String reason,
  required String note,
  required DateTime now,
}) => db.runTx((tx) async {
  staff = await lockStaff(tx, staff);
  final isAdmin = staff.role == StaffRole.admin;
  final max = (await Settings.load(tx))['moderator_block_days'];
  if (!isAdmin && (days == null || days > max)) {
    throw ApiError(409, 'blockLimit', {'max': max});
  }
  // Новая заявка, сообщение и назначение сотрудником берут ту же строку.
  final found = await tx.row('SELECT id FROM users WHERE id = @id FOR UPDATE', {
    'id': user,
  });
  if (found == null) throw ApiError.notFound;
  checkNotOwn(staff, [user]);
  if (await findStaff(tx, user) != null) throw const ApiError(409, 'isStaff');
  final old = await _current(tx, staff, user, now);
  final until = days == null ? null : now.add(Duration(days: days));

  await _lockBookings(tx, user);
  final plan = await _plan(tx, user, until: until, now: now);
  if (old != null) await _lift(tx, staff, old, 'Заменена новой', now);
  await tx.rows(
    'INSERT INTO user_blocks (user_id, starts_at, ends_at, reason, note, '
    'staff_id, staff_role) VALUES (@id, @now::timestamptz, '
    '@until::timestamptz, @reason, @note, @staff, @role)',
    {
      'id': user,
      'now': now,
      'until': until,
      'reason': reason,
      'note': note,
      'staff': staff.id,
      'role': staff.role.name,
    },
  );
  await tx.rows('DELETE FROM sessions WHERE user_id = @id', {'id': user});
  for (final row in plan.cancelled) {
    await cancelByStaff(tx, row['id'] as int, now);
  }
  for (final row in plan.frozen) {
    await openProblem(tx, row['id'] as int, reason: '', by: 'staff', at: now);
  }
  List<Object?> ids(List<Row> rows) => [for (final row in rows) row['id']];
  await logStaff(
    tx,
    staff,
    action: 'user.block',
    target: 'user',
    targetId: user,
    userId: user,
    before: old == null ? null : {'until': old['ends_at']},
    after: {
      'until': until,
      'note': note,
      'cancelled': ids(plan.cancelled),
      'frozen': ids(plan.frozen),
      'needHands': ids(plan.hands),
    },
    reason: reason,
    at: now,
  );
  return plan;
});

/// Отменённые записи снятие не возвращает. Не заблокирован: ничего не делает.
Future<void> _unblock(
  Pool<void> db,
  Staff staff,
  int user, {
  required String reason,
  required DateTime now,
}) => db.runTx((tx) async {
  staff = await lockStaff(tx, staff);
  checkNotOwn(staff, [user]);
  final found = await tx.row('SELECT id FROM users WHERE id = @id FOR UPDATE', {
    'id': user,
  });
  if (found == null) throw ApiError.notFound;
  final old = await _current(tx, staff, user, now);
  if (old == null) return;
  await _lift(tx, staff, old, reason, now);
  await logStaff(
    tx,
    staff,
    action: 'user.unblock',
    target: 'user',
    targetId: user,
    userId: user,
    before: {'until': old['ends_at'], 'reason': old['reason']},
    reason: reason,
    at: now,
  );
});

/// Действующая блокировка. Поставил админ, а это модератор: `blockByAdmin`.
Future<Row?> _current(Session tx, Staff staff, int user, DateTime now) async {
  final row = await tx.row(
    'SELECT * FROM user_blocks WHERE user_id = @id AND lifted_at IS NULL '
    'AND (ends_at IS NULL OR ends_at > @now::timestamptz)',
    {'id': user, 'now': now},
  );
  if (row != null &&
      staff.role != StaffRole.admin &&
      row['staff_role'] != StaffRole.moderator.name) {
    throw const ApiError(409, 'blockByAdmin');
  }
  return row;
}

Future<void> _lift(
  Session tx,
  Staff staff,
  Row block,
  String reason,
  DateTime now,
) => tx.rows(
  'UPDATE user_blocks SET lifted_at = @now::timestamptz, lifted_by = @staff, '
  'lift_reason = @reason WHERE id = @id',
  {'id': block['id'], 'staff': staff.id, 'reason': reason, 'now': now},
);

/// Замки на всех мастеров, с кем у человека действующие записи, и на сами
/// записи. Каждый вид сразу весь и по возрастанию, как в `lockMaster`.
Future<void> _lockBookings(Session tx, int user) async {
  const open = "status IN ('pending', 'moving', 'accepted', 'working', 'done')";
  await tx.rows(
    'SELECT 1 AS yes FROM masters WHERE id = @id OR id IN ('
    'SELECT master_id FROM bookings WHERE client_id = @id AND $open) '
    'ORDER BY id FOR NO KEY UPDATE',
    {'id': user},
  );
  await tx.rows(
    'SELECT 1 AS yes FROM bookings WHERE (client_id = @id OR master_id = @id) '
    'AND $open ORDER BY id FOR UPDATE',
    {'id': user},
  );
}

/// Отменяет запись без последствий для обеих сторон. [travelTo]: кому плата
/// за проезд, если она списана. Ещё списывается: вернёт `Payments`, когда
/// провайдер ответит.
Future<void> cancelByStaff(
  Session tx,
  int booking,
  DateTime now, {
  String travelTo = 'client',
}) async {
  await tx.rows(
    "UPDATE bookings SET status = 'cancelled', closed_reason = 'service', "
    'holds = false WHERE id = @id',
    {'id': booking},
  );
  await logBooking(tx, booking, 'cancelled', 'staff', now);
  await movePayment(
    tx,
    booking,
    travelTo == 'master' ? 'released' : 'refunding',
    now,
  );
}
