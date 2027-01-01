import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';
import 'schedule.dart';

/// Сотрудники: кто они, что им можно и журнал всего, что они изменили.

/// Модератор разбирает споры и жалобы, админ может всё и назначает остальных.
enum StaffRole { moderator, admin }

/// Сотрудник, который прислал запрос. [name] можно показать людям.
typedef Staff = ({int id, StaffRole role, String name});

const _staffOnly = ApiError(403, 'staffOnly');
const _adminOnly = ApiError(403, 'adminOnly');

/// Пускает только сотрудников, с [admin] только админов. Роль читаем из базы
/// на каждый запрос: сняли, и следующий запрос уже не пройдёт.
///
/// Не вошёл: 401. Заблокирован: 403 `blocked`. Не сотрудник: `staffOnly`.
/// Модератор там, где нужен админ: `adminOnly`.
Future<Staff> requireStaff(
  Request request,
  Session db, {
  bool admin = false,
}) async {
  final staff = await findStaff(db, await requireUser(request, db));
  if (staff == null) throw _staffOnly;
  if (admin && staff.role != StaffRole.admin) throw _adminOnly;
  return staff;
}

/// Роль человека. null, если он не сотрудник или с роли сняли.
Future<Staff?> findStaff(Session db, int user) async {
  final row = await db.row('SELECT * FROM active_staff WHERE id = @id', {
    'id': user,
  });
  return row == null
      ? null
      : (
          id: user,
          role: StaffRole.values.byName(row['role'] as String),
          name: row['name'] as String,
        );
}

/// Своими заказами и жалобами на себя сотрудник не занимается.
void checkNotOwn(Staff staff, Iterable<int?> people) {
  if (people.contains(staff.id)) throw const ApiError(409, 'ownCase');
}

/// Почему сотрудник это делает. Без причины ничего не меняем.
String readReason(Map<String, dynamic> body) {
  final value = body['reason'];
  final length = value is String ? value.trim().length : 0;
  if (length < 3) throw const ApiError(400, 'reasonRequired');
  return body.text('reason', max: 500);
}

/// Пишет в журнал. Звать в той же транзакции, что и само изменение: либо
/// сохранится и то и другое, либо ничего.
///
/// [staff] null: команда на компьютере. [bookingId] и [userId]: в чьей ещё
/// карточке показать строку. Телефон, адрес и текст переписки в [before]
/// и [after] не класть.
Future<void> logStaff(
  Session tx,
  Staff? staff, {
  required String action,
  required String target,
  required int targetId,
  int? bookingId,
  int? userId,
  Object? before,
  Object? after,
  String reason = '',
  required DateTime at,
}) => tx.rows(
  '''
  INSERT INTO staff_log (staff_id, role, name, action, target, target_id,
    booking_id, user_id, before, after, reason, at)
  VALUES (@staff::bigint, @role, @name, @action, @target, @id,
    @booking::bigint, @user::bigint, @before::text::jsonb, @after::text::jsonb,
    @reason, @at::timestamptz)
  ''',
  {
    'staff': staff?.id,
    'role': staff?.role.name,
    'name': staff?.name,
    'action': action,
    'target': target,
    'id': targetId,
    'booking': bookingId,
    'user': userId,
    'before': before == null ? null : jsonText(before),
    'after': after == null ? null : jsonText(after),
    'reason': reason,
    'at': at,
  },
);

/// Адреса сотрудников и журнала.
void addStaffRoutes(Router router, Pool<void> db, Clock clock) {
  router.get('/staff/me', (Request request) async {
    final staff = await requireStaff(request, db);
    return json({'id': staff.id, 'role': staff.role.name, 'name': staff.name});
  });

  /// Журнал, сначала новое. Модератор видит только свои действия.
  router.get('/staff/log', (Request request) async {
    final staff = await requireStaff(request, db);
    final query = request.url.queryParameters;
    final only = staff.role == StaffRole.admin
        ? queryId(request, 'staffId')
        : staff.id;
    return json(
      await loadStaffLog(
        db,
        where:
            '(@staff::bigint IS NULL OR staff_id = @staff::bigint) '
            'AND (@action::text IS NULL OR action = @action::text) '
            'AND (@target::text IS NULL OR target = @target::text) '
            'AND (@targetId::bigint IS NULL OR target_id = @targetId::bigint)',
        values: {
          'staff': only,
          'action': query['action'],
          'target': query['target'],
          'targetId': queryId(request, 'targetId'),
        },
        before: queryId(request, 'before'),
      ),
    );
  });

  router.get('/staff/team', (Request request) async {
    await requireStaff(request, db, admin: true);
    return json({'items': await loadTeam(db)});
  });

  /// Назначить, сменить роль или имя. Отвечает всем списком.
  router.put('/staff/team/<id|[0-9]+>', (Request request, String id) async {
    final staff = await requireStaff(request, db, admin: true);
    final body = await readJson(request);
    await setStaff(
      db,
      pathId(id),
      StaffRole.values.byName(
        body.oneOf('role', StaffRole.values.asNameMap().keys.toSet()),
      ),
      body.text('name', max: 40),
      by: staff,
      reason: readReason(body),
      now: clock(),
    );
    return json({'items': await loadTeam(db)});
  });

  router.post('/staff/team/<id|[0-9]+>/remove', (
    Request request,
    String id,
  ) async {
    final staff = await requireStaff(request, db, admin: true);
    await removeStaff(
      db,
      pathId(id),
      by: staff,
      reason: readReason(await readJson(request)),
      now: clock(),
    );
    return json({'items': await loadTeam(db)});
  });
}

/// Номер из адреса. Слишком длинный: такого нет.
int pathId(String text) => int.tryParse(text) ?? (throw ApiError.notFound);

/// Действия одного сотрудника идут по очереди, иначе предел за сутки
/// не удержать. Роль читаем заново: пока ждали, её могли снять. Замок брать
/// первым, раньше людей, мастеров и записей.
Future<Staff> lockStaff(Session tx, Staff staff) async {
  await tx.rows(
    'SELECT 1 AS yes FROM staff WHERE user_id = @id FOR NO KEY UPDATE',
    {'id': staff.id},
  );
  return await findStaff(tx, staff.id) ?? (throw _staffOnly);
}

/// Страница журнала. [where] это условие запроса: в него ничего из запроса
/// человека не вклеивать, только имена из [values].
Future<Row> loadStaffLog(
  Session db, {
  required String where,
  required Map<String, Object?> values,
  int? before,
}) async => page(
  await db.rows(
    '''
    SELECT id, CASE WHEN staff_id IS NOT NULL THEN jsonb_build_object(
        'id', staff_id, 'name', name, 'role', role) END AS by,
      action, target, target_id AS "targetId", booking_id AS "bookingId",
      user_id AS "userId", before, after, reason, at
    FROM staff_log
    WHERE ($where) AND (@cursor::bigint IS NULL OR id < @cursor::bigint)
    ORDER BY id DESC LIMIT ${pageSize + 1}
    ''',
    {...values, 'cursor': before},
  ),
  (row) => row['id'] as int,
);

/// Кто работает сейчас, сначала админы.
Future<List<Row>> loadTeam(Session db) => db.rows(
  'SELECT user_id AS id, name, role, created_at AS since FROM staff '
  "WHERE removed_at IS NULL ORDER BY role <> 'admin', created_at, user_id",
);

/// Назначает сотрудника или меняет его роль и имя. То же самое ещё раз
/// ничего не меняет и в журнал не пишет.
Future<void> setStaff(
  Pool<void> db,
  int user,
  StaffRole role,
  String name, {
  required Staff? by,
  required String reason,
  required DateTime now,
}) => db.runTx((tx) async {
  await _lockTeam(tx, by);
  // Пока назначаем, заблокировать этого человека не успеют.
  final person = await tx.row(
    'SELECT id FROM users WHERE id = @id FOR UPDATE',
    {'id': user},
  );
  if (person == null) throw ApiError.notFound;
  // Отдельным запросом: пока ждали строку, его могли заблокировать.
  final state = await tx.row(
    'SELECT current_block(@id, @now::timestamptz) IS NOT NULL AS blocked',
    {'id': user, 'now': now},
  );
  if (state!['blocked'] as bool) throw const ApiError(409, 'personBlocked');
  final old = await findStaff(tx, user);
  if (old?.role == role && old?.name == name) return;
  if (old?.role == StaffRole.admin && role != StaffRole.admin) {
    await _checkNotLast(tx, user);
  }
  await tx.rows(
    '''
    INSERT INTO staff (user_id, role, name, created_at)
    VALUES (@id, @role, @name, @now::timestamptz)
    ON CONFLICT (user_id) DO UPDATE SET role = excluded.role,
      name = excluded.name, removed_at = NULL,
      created_at = CASE WHEN staff.removed_at IS NULL THEN staff.created_at
        ELSE excluded.created_at END
    ''',
    {'id': user, 'role': role.name, 'name': name, 'now': now},
  );
  await logStaff(
    tx,
    by,
    action: 'team.set',
    target: 'staff',
    targetId: user,
    userId: user,
    before: _teamJson(old),
    after: {'role': role.name, 'name': name},
    reason: reason,
    at: now,
  );
});

/// Снимает с роли. Уже снят: ничего не меняет.
Future<void> removeStaff(
  Pool<void> db,
  int user, {
  required Staff? by,
  required String reason,
  required DateTime now,
}) => db.runTx((tx) async {
  await _lockTeam(tx, by);
  final old = await findStaff(tx, user);
  if (old == null) {
    final known = await tx.row(
      'SELECT 1 AS yes FROM staff WHERE user_id = @id',
      {'id': user},
    );
    if (known == null) throw ApiError.notFound;
    return;
  }
  if (old.role == StaffRole.admin) await _checkNotLast(tx, user);
  await tx.rows(
    'UPDATE staff SET removed_at = @now::timestamptz WHERE user_id = @id',
    {'id': user, 'now': now},
  );
  await logStaff(
    tx,
    by,
    action: 'team.remove',
    target: 'staff',
    targetId: user,
    userId: user,
    before: _teamJson(old),
    reason: reason,
    at: now,
  );
});

Row? _teamJson(Staff? staff) =>
    staff == null ? null : {'role': staff.role.name, 'name': staff.name};

/// Состав меняем по очереди. Пока ждали, [by] могли самого снять с роли:
/// иначе два админа сняли бы друг друга одновременно.
Future<void> _lockTeam(Session tx, Staff? by) async {
  await tx.rows(
    "SELECT pg_advisory_xact_lock(hashtextextended('staff', 0))::text",
  );
  if (by == null) return;
  final now = await findStaff(tx, by.id);
  if (now?.role != StaffRole.admin) throw _adminOnly;
}

/// Без админа назначить нового было бы некому.
Future<void> _checkNotLast(Session tx, int user) async {
  final other = await tx.row(
    "SELECT 1 AS yes FROM active_staff WHERE role = 'admin' AND id <> @id "
    'LIMIT 1',
    {'id': user},
  );
  if (other == null) throw const ApiError(409, 'lastAdmin');
}

/// Чей это номер. null, если по нему ещё не входили.
Future<int?> userByPhone(Session db, String phone) async {
  final row = await db.row(
    "SELECT user_id FROM identities WHERE provider = 'phone' "
    'AND subject = @phone',
    {'phone': phone},
  );
  return row?['user_id'] as int?;
}

/// Входит ли по этому номеру сотрудник.
Future<bool> isStaffPhone(Session db, String phone) async {
  final user = await userByPhone(db, phone);
  return user != null && await findStaff(db, user) != null;
}
