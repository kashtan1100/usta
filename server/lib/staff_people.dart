import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';
import 'masters.dart';
import 'schedule.dart';
import 'staff.dart';
import 'staff_bookings.dart';
import 'support.dart';

/// Люди глазами сотрудника: поиск, карточка, имя, аватар, заметки и сводка.
///
/// Телефон и почта в ответах скрыты точками. Открыть их можно отдельно,
/// с причиной, и это остаётся в журнале.
void addStaffPeopleRoutes(Router router, Pool<void> db, Clock clock) {
  /// Роль, имя и пределы. У админа пределов нет: `limits` null.
  router.get('/staff/me', (Request request) async {
    final staff = await requireStaff(request, db);
    return json({
      'id': staff.id,
      'role': staff.role.name,
      'name': staff.name,
      'limits': await _limits(db, staff, clock()),
    });
  });

  /// Сколько чего ждёт сотрудника. `newTickets`: обращения без ответственного,
  /// `myUnread`: непрочитанное в тех, что он взял.
  router.get('/staff/summary', (Request request) async {
    final staff = await requireStaff(request, db);
    final tickets = await supportCounts(db, staff);
    return json({
      ...?await db.row(
        '''
        SELECT
          (SELECT count(*)::int FROM disputes WHERE winner IS NULL)
            AS "noShows",
          (SELECT count(*)::int FROM work_problems WHERE winner IS NULL)
            AS "workProblems",
          (SELECT count(*)::int FROM bookings b
            WHERE ${bookingIssues['needHands']}) AS "needHands",
          (SELECT count(*)::int FROM bookings b
            WHERE ${bookingIssues['stuckPayment']}) AS "stuckPayments",
          (SELECT count(*)::int FROM users
            WHERE current_block(id, @now::timestamptz) IS NOT NULL) AS blocked
        ''',
        {'now': clock()},
      ),
      'newTickets': tickets['new'],
      'myUnread': tickets['mineUnread'],
    });
  });

  router.get('/staff/users', (Request request) async {
    await requireStaff(request, db);
    final query = request.url.queryParameters;
    return json(
      await _search(
        db,
        text: (query['q'] ?? '').trim(),
        role: query['role'] == null
            ? null
            : query.oneOf('role', const {'client', 'master', 'staff'}),
        onlyBlocked: query['blocked'] == 'true',
        before: queryId(request, 'before'),
        now: clock(),
      ),
    );
  });

  router.get('/staff/users/<id|[0-9]+>', (Request request, String id) async {
    final staff = await requireStaff(request, db);
    return json(await staffUser(db, staff, pathId(id), clock()));
  });

  /// Телефон и почта целиком. Просмотр пишется в журнал.
  router.post('/staff/users/<id|[0-9]+>/contacts', (
    Request request,
    String id,
  ) async {
    final staff = await requireStaff(request, db);
    final reason = readReason(await readJson(request));
    final user = pathId(id);
    return json(
      await db.runTx((tx) async {
        await logView(
          tx,
          staff,
          action: 'user.contacts',
          target: 'user',
          id: user,
          userId: user,
          reason: reason,
          now: clock(),
          check: () => _person(tx, staff, user),
        );
        return {
          'identities': await tx.rows(
            'SELECT provider, display FROM identities WHERE user_id = @id '
            'ORDER BY provider',
            {'id': user},
          ),
        };
      }),
    );
  });

  /// Общий ход правки человека: замки, [change] и карточка в ответ.
  void edit(
    String method,
    String path,
    Future<void> Function(Session tx, Staff staff, Row user, Row body) change,
  ) => router.add(method, path, (Request request, String id) async {
    final staff = await requireStaff(request, db);
    final body = await readJson(request);
    readReason(body);
    await db.runTx((tx) async {
      final now = await lockStaff(tx, staff);
      await change(tx, now, await _person(tx, now, pathId(id)), body);
    });
    return json(await staffUser(db, staff, pathId(id), clock()));
  });

  edit('PATCH', '/staff/users/<id|[0-9]+>', (tx, staff, user, body) async {
    final name = body.text('name', max: 80);
    if (name == user['name']) return;
    await tx.rows('UPDATE users SET name = @name WHERE id = @id', {
      'id': user['id'],
      'name': name,
    });
    await _log(tx, staff, user, body, clock(), 'user.name', 'name', name);
  });

  /// Убрать аватар или вернуть. Сам файл остаётся. Человек уже поставил
  /// другой: `avatarChanged`.
  edit('POST', '/staff/users/<id|[0-9]+>/avatar', (
    tx,
    staff,
    user,
    body,
  ) async {
    final isHidden = body.flag('hidden');
    final current = user['avatar'] as String?;
    final hidden = user['hidden_avatar'] as String?;
    if (isHidden ? current == null : hidden == null) return;
    if (!isHidden && current != null) {
      throw const ApiError(409, 'avatarChanged');
    }
    await tx.rows(
      'UPDATE users SET avatar = @avatar, hidden_avatar = @hidden '
      'WHERE id = @id',
      {
        'id': user['id'],
        'avatar': isHidden ? null : hidden,
        'hidden': isHidden ? current : null,
      },
    );
    await _log(
      tx,
      staff,
      user,
      body,
      clock(),
      'user.avatar',
      'avatar',
      isHidden ? null : hidden,
    );
  });

  /// Заметка к человеку или заказу, видна в его журнале.
  router.post('/staff/notes', (Request request) async {
    final staff = await requireStaff(request, db);
    final body = await readJson(request);
    final target = body.oneOf('target', const {'user', 'booking'});
    final id = body.integer('id', min: 1, max: 1 << 52);
    final text = body.text('text', max: 1000);
    await db.runTx((tx) async {
      final isUser = target == 'user';
      if (isUser) {
        await _person(tx, staff, id);
      } else {
        await bookingPeople(tx, staff, id);
      }
      await logStaff(
        tx,
        staff,
        action: '$target.note',
        target: target,
        targetId: id,
        userId: isUser ? id : null,
        bookingId: isUser ? null : id,
        reason: text,
        at: clock(),
      );
    });
    return json({'ok': true});
  });
}

/// Строка человека под замком. Себя сотрудник не правит: `ownCase`.
Future<Row> _person(Session tx, Staff staff, int id) async {
  final row = await tx.row(
    'SELECT id, name, avatar, hidden_avatar FROM users WHERE id = @id '
    'FOR NO KEY UPDATE',
    {'id': id},
  );
  if (row == null) throw ApiError.notFound;
  checkNotOwn(staff, [id]);
  return row;
}

/// Строка журнала о том, что у человека сменилось поле [field].
Future<void> _log(
  Session tx,
  Staff staff,
  Row user,
  Row body,
  DateTime now,
  String action,
  String field,
  String? value,
) => logStaff(
  tx,
  staff,
  action: action,
  target: 'user',
  targetId: user['id'] as int,
  userId: user['id'] as int,
  before: {field: user[field]},
  after: {field: value},
  reason: readReason(body),
  at: now,
);

/// Что модератор смотрит по отдельной просьбе.
const _views = "('user.contacts', 'booking.address', 'booking.messages')";

/// Сколько разного сотрудник открыл за последние сутки.
Future<int> _viewed(Session db, Staff staff, DateTime now) async {
  final row = await db.row(
    'SELECT count(*)::int AS count FROM staff_log WHERE staff_id = @id '
    'AND action IN $_views AND at > @since::timestamptz',
    {'id': staff.id, 'since': now.subtract(const Duration(days: 1))},
  );
  return row!['count'] as int;
}

/// Пишет в журнал, что сотрудник открыл личное, и держит предел модератора.
/// То же самое ещё раз в течение часа не считаем и не пишем. [check] проверяет,
/// можно ли ему это видеть.
Future<void> logView(
  Session tx,
  Staff staff, {
  required String action,
  required String target,
  required int id,
  int? userId,
  int? bookingId,
  required String reason,
  required DateTime now,
  required Future<void> Function() check,
}) async {
  staff = await lockStaff(tx, staff);
  await check();
  final recent = await tx.row(
    'SELECT 1 AS yes FROM staff_log WHERE staff_id = @staff '
    'AND action = @action AND target_id = @id '
    'AND at > @since::timestamptz LIMIT 1',
    {
      'staff': staff.id,
      'action': action,
      'id': id,
      'since': now.subtract(const Duration(hours: 1)),
    },
  );
  if (recent != null) return;
  if (staff.role != StaffRole.admin) {
    final max = (await Settings.load(tx))['moderator_views_per_day'];
    if (await _viewed(tx, staff, now) >= max) {
      throw ApiError(409, 'viewsLimit', {'max': max});
    }
  }
  await logStaff(
    tx,
    staff,
    action: action,
    target: target,
    targetId: id,
    userId: userId,
    bookingId: bookingId,
    reason: reason,
    at: now,
  );
}

/// Пределы модератора и сколько из них осталось.
Future<Row?> _limits(Session db, Staff staff, DateTime now) async {
  if (staff.role == StaffRole.admin) return null;
  final settings = await Settings.load(db);
  final refunds = await db.row(
    'SELECT coalesce(sum(labor + materials), 0)::bigint AS day '
    "FROM staff_refunds WHERE staff_id = @id AND staff_role = 'moderator' "
    'AND at > @since::timestamptz',
    {'id': staff.id, 'since': now.subtract(const Duration(days: 1))},
  );
  final dayMax = settings['moderator_refund_day_max'];
  final views = settings['moderator_views_per_day'];
  int left(int max, int used) => used > max ? 0 : max - used;
  return {
    'refundMax': settings['moderator_refund_max'],
    'refundDayMax': dayMax,
    'refundDayLeft': left(dayMax, refunds!['day'] as int),
    'blockDays': settings['moderator_block_days'],
    'viewsPerDay': views,
    'viewsLeft': left(views, await _viewed(db, staff, now)),
  };
}

/// Поиск людей, сначала новые. [text]: часть имени, номер в базе или телефон
/// целиком. По части телефона не ищем: так можно было бы его подобрать.
Future<Row> _search(
  Session db, {
  required String text,
  required String? role,
  required bool onlyBlocked,
  required int? before,
  required DateTime now,
}) async {
  if (text.length > 80 || text.contains('\u0000')) throw ApiError.badRequest;
  // Может быть с плюсом, пробелами и скобками.
  final isNumber = RegExp(r'^[\d\s()+-]+$').hasMatch(text);
  final digits = isNumber ? text.replaceAll(RegExp(r'\D'), '') : '';
  final phone = digits.length == 12 && digits.startsWith('998')
      ? digits.substring(3)
      : digits;
  final rows = await db.rows(
    '''
    SELECT u.id, u.name, u.avatar, m.full_name AS "masterName",
      u.created_at AS "createdAt",
      (SELECT role FROM active_staff WHERE id = u.id) AS staff,
      current_block(u.id, @now::timestamptz) IS NOT NULL AS blocked
    FROM users u LEFT JOIN masters m ON m.id = u.id
    WHERE (@text = ''
        OR @number::boolean AND (u.id = @id::bigint OR u.id IN (
          SELECT user_id FROM identities
          WHERE provider = 'phone' AND subject = @phone))
        OR NOT @number::boolean
          AND (u.name ILIKE @like OR m.full_name ILIKE @like))
      AND CASE @role::text WHEN 'master' THEN m.id IS NOT NULL
        WHEN 'client' THEN m.id IS NULL
        WHEN 'staff' THEN u.id IN (SELECT id FROM active_staff)
        ELSE true END
      AND (NOT @blocked::boolean
        OR current_block(u.id, @now::timestamptz) IS NOT NULL)
      AND (@before::bigint IS NULL OR u.id < @before::bigint)
    ORDER BY u.id DESC LIMIT ${pageSize + 1}
    ''',
    {
      'text': text,
      'number': isNumber,
      'id': digits.length < 16 ? int.tryParse(digits) : null,
      'phone': phone,
      // Знаки шаблона в имени это просто буквы.
      'like':
          '%${text.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%',
      'role': role,
      'blocked': onlyBlocked,
      'before': before,
      'now': now,
    },
  );
  return page(rows, (row) => row['id'] as int);
}

/// Прячет телефон, почту и имя в Telegram: хватает, чтобы узнать, но не
/// чтобы написать.
String maskLogin(String provider, String display) {
  if (provider == 'phone') {
    final digits = display.replaceAll(RegExp(r'\D'), '');
    return '•••••••${digits.substring(digits.length < 2 ? 0 : digits.length - 2)}';
  }
  final letters = display.runes.where((rune) => rune != 0x40).take(1);
  return '${String.fromCharCodes(letters)}•••';
}

/// Карточка человека. Телефон и почта скрыты. Свою сотрудник не открывает.
Future<Row> staffUser(Session db, Staff staff, int id, DateTime now) async {
  checkNotOwn(staff, [id]);
  final row = await db.row(
    '''
    SELECT u.id, u.name, u.avatar, u.hidden_avatar IS NOT NULL
        AS "avatarHidden", u.role, u.created_at AS "createdAt",
      (SELECT role FROM active_staff WHERE id = u.id) AS staff,
      coalesce((SELECT jsonb_agg(jsonb_build_object('provider', provider,
          'display', display) ORDER BY provider)
        FROM identities WHERE user_id = u.id), '[]') AS logins,
      coalesce((SELECT jsonb_agg(jsonb_build_object('id', k.id,
          'at', k.starts_at, 'until', k.ends_at, 'reason', k.reason,
          'note', k.note, 'by', ${staffName('k.staff_id')},
          'liftedAt', k.lifted_at, 'liftedBy', ${staffName('k.lifted_by')},
          'liftReason', k.lift_reason, 'active', k.lifted_at IS NULL
            AND (k.ends_at IS NULL OR k.ends_at > @now::timestamptz))
          ORDER BY k.id DESC)
        FROM user_blocks k WHERE k.user_id = u.id), '[]') AS blocks,
      jsonb_build_object(
        'asClient', (SELECT count(*) FROM bookings WHERE client_id = u.id),
        'asMaster', (SELECT count(*) FROM bookings WHERE master_id = u.id),
        'disputes', (SELECT count(*) FROM disputes d
          JOIN bookings b ON b.id = d.booking_id
          WHERE u.id IN (b.client_id, b.master_id)),
        'workProblems', (SELECT count(*) FROM work_problems w
          JOIN bookings b ON b.id = w.booking_id
          WHERE u.id IN (b.client_id, b.master_id)),
        'lateCancels', (SELECT count(*) FROM client_events
          WHERE client_id = u.id AND kind = 'late_cancel'),
        'falseNoShows', (SELECT count(*) FROM client_events
          WHERE client_id = u.id AND kind = 'false_no_show')) AS counts
    FROM users u WHERE u.id = @id
    ''',
    {'id': id, 'now': now},
  );
  if (row == null) throw ApiError.notFound;
  final blocks = (row['blocks'] as List).cast<Row>();
  final log = await loadStaffLog(
    db,
    where: 'user_id = @user',
    values: {'user': id},
  );
  return {
    ...row,
    'logins': [
      for (final login in (row['logins'] as List).cast<Row>())
        {
          'provider': login['provider'],
          'display': maskLogin(
            login['provider'] as String,
            login['display'] as String,
          ),
        },
    ],
    'blocked': blocks.where((block) => block['active'] as bool).firstOrNull,
    'blocks': [
      for (final block in blocks)
        if (!(block['active'] as bool)) block,
    ],
    'master': await _master(db, id, now),
    'log': log['items'],
  };
}

/// Анкета мастера и его работы, спрятанные тоже. null: он не мастер.
Future<Row?> _master(Session db, int id, DateTime now) => db.row(
  '''
  SELECT m.full_name AS "fullName", m.trades, m.other_trade AS "otherTrade",
    m.experience, m.districts, m.about, m.price_from AS "priceFrom",
    m.hour_price AS "hourPrice", r.rating, coalesce(r.reviews, 0) AS reviews,
    q.level, q.paused_until AS "pausedUntil", q.accepts_of_10 AS "acceptsOf10",
    coalesce((SELECT jsonb_agg($workJson
        || jsonb_build_object('hidden', hidden_at IS NOT NULL)
        ORDER BY created_at DESC, id DESC)
      FROM works WHERE master_id = m.id), '[]') AS works
  FROM masters m LEFT JOIN master_ratings r ON r.master_id = m.id
  JOIN master_reliability(@now::timestamptz, @id::bigint) q
    ON q.master_id = m.id
  WHERE m.id = @id
  ''',
  {'id': id, 'now': now},
);
