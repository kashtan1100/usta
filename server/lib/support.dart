import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'files.dart';
import 'http.dart';
import 'photo.dart';
import 'schedule.dart';
import 'staff.dart';
import 'visits.dart';

/// Чат с поддержкой. Человек пишет обращение, сотрудник берёт его себе
/// и отвечает. Здесь адреса человека, адреса сотрудника в [_addStaffRoutes].
///
/// Заметки, передачи и всё, что сотрудники пишут друг другу, человеку
/// не отдаём ни в одном ответе.
void addSupportRoutes(Router router, Pool<void> db, Files files, Clock clock) {
  const path = '/support/tickets/<id|[0-9]+>';

  /// Поддержка открыта и заблокированному, остальное ему закрыто.
  Future<int> person(Request request) =>
      requireUser(request, db, allowBlocked: true);

  router.get('/support/tickets', (Request request) async {
    final user = await person(request);
    return json(await _loadTickets(db, user, queryId(request, 'before')));
  });

  router.post('/support/tickets', (Request request) async {
    final user = await person(request);
    final body = await readJson(request);
    return json(await _create(db, files, user, body, clock()));
  });

  /// Страницы как в `/chats`: внутри сначала старые.
  router.get('$path/messages', (Request request, String id) async {
    final user = await person(request);
    final ticket = await _ticketOf(db, user, _idOf(id));
    final messages = await _loadMessages(
      db,
      request,
      ticket['id'] as int,
      _personMessage,
      where: 'NOT m.internal',
    );
    return json({'ticket': ticket, ...messages});
  });

  router.post('$path/messages', (Request request, String id) async {
    final user = await person(request);
    final body = await readJson(request);
    return json(await _write(db, files, user, _idOf(id), body, clock()));
  });

  /// Прочитано до сообщения `upTo` включительно. Назад не сдвигается.
  router.post('$path/read', (Request request, String id) async {
    final user = await person(request);
    final upTo = (await readJson(request)).integer('upTo', max: maxJsonId);
    final found = await db.row(
      'UPDATE support_tickets '
      'SET user_read = greatest(user_read, least(@upTo::bigint, last_id)) '
      'WHERE id = @id AND user_id = @user RETURNING id',
      {'id': _idOf(id), 'user': user, 'upTo': upTo},
    );
    if (found == null) throw ApiError.notFound;
    return json({'ok': true});
  });

  /// Вопрос решён. Снова открыть: написать ещё.
  router.post('$path/close', (Request request, String id) async {
    final user = await person(request);
    return json(
      await db.runTx((tx) async {
        final ticket = await _lock(tx, _idOf(id), owner: user);
        if (ticket['state'] != 'closed') {
          await _close(tx, ticket, clock());
        }
        return {'ticket': await _ticketOf(tx, user, _idOf(id))};
      }),
    );
  });

  /// Фото из обращения: его хозяину и сотрудникам.
  router.get('/support/files/<name|[0-9a-f]{32}>/<size|s|l>', (
    Request request,
    String name,
    String size,
  ) async {
    final user = await person(request);
    final own = await db.row(
      'SELECT 1 AS yes FROM support_messages m '
      'JOIN support_tickets t ON t.id = m.ticket_id '
      'WHERE m.file = @file AND t.user_id = @user AND NOT m.internal LIMIT 1',
      {'file': name, 'user': user},
    );
    if (own == null && !await _canStaffOpen(db, request, name)) {
      throw ApiError.notFound;
    }
    return Response.ok(
      await files.read(name, size, isPrivate: true),
      headers: {
        'content-type': 'image/jpeg',
        // На общем компьютере после выхода чек не должен остаться в браузере.
        'cache-control': 'private, no-store',
        'x-content-type-options': 'nosniff',
        'vary': 'origin',
      },
    );
  });

  _addStaffRoutes(router, db, files, clock);
}

/// Сотрудник, и обращение не о нём самом. Остальным фото как будто нет.
Future<bool> _canStaffOpen(Session db, Request request, String name) async {
  final int user;
  try {
    user = (await requireStaff(request, db)).id;
  } on ApiError {
    return false;
  }
  final found = await db.row(
    'SELECT 1 AS yes FROM support_messages m '
    'JOIN support_tickets t ON t.id = m.ticket_id '
    'WHERE m.file = @file AND $_notOwn LIMIT 1',
    {'file': name, 'staff': user},
  );
  return found != null;
}

/// О чём обращение. Те же имена в приложении.
const _topics = {
  'booking', 'payment', 'noShow', 'work', 'account', 'app', 'other', //
};

const _maxText = 4000;
const _maxPhotos = 5;

int _idOf(String id) => int.tryParse(id) ?? (throw ApiError.notFound);

// ---------- Человек ----------

/// Сообщение для человека. `key` только у своих: приложение узнаёт по нему,
/// что ушло.
const _personMessage = '''
  jsonb_build_object(
    'id', m.id, 'mine', m.sender = 'user', 'text', m.text, 'photo', m.file,
    'at', m.created_at,
    'agent', CASE WHEN m.sender = 'staff' THEN
      (SELECT name FROM staff WHERE user_id = m.author_id) END,
    'key', CASE WHEN m.sender = 'user' THEN m.key END)''';

/// Обращение для человека. О сотруднике только имя.
const _personTicket =
    '''
  SELECT t.id, t.side, t.topic, t.state, t.created_at AS "createdAt",
    t.closed_at AS "closedAt", t.closed_by AS "closedBy",
    (SELECT name FROM active_staff WHERE id = t.assignee_id) AS agent,
    (SELECT jsonb_build_object('id', b.id, 'task', b.task,
      'startsAt', b.starts_at, 'status', b.status)
      FROM bookings b WHERE b.id = t.booking_id) AS booking,
    (SELECT count(*)::int FROM support_messages m
      WHERE m.ticket_id = t.id AND m.id > t.user_read AND m.sender = 'staff'
        AND NOT m.internal) AS unread,
    (SELECT $_personMessage FROM support_messages m
      WHERE m.id = t.last_id) AS last
  FROM support_tickets t''';

Future<Row> _loadTickets(Session db, int user, int? before) async {
  final rows = await db.rows(
    '$_personTicket WHERE t.user_id = @user '
    '${before == null ? '' : 'AND t.last_id < @before '}'
    'ORDER BY t.last_id DESC LIMIT ${pageSize + 1}',
    {'user': user, 'before': ?before},
  );
  final unread = await db.row(
    'SELECT count(*)::int AS count FROM support_tickets t '
    'JOIN support_messages m ON m.ticket_id = t.id AND m.id > t.user_read '
    "WHERE t.user_id = @user AND m.sender = 'staff' AND NOT m.internal",
    {'user': user},
  );
  return {
    ...page(rows, (last) => (last['last'] as Row)['id'] as int),
    // По всем обращениям, а не только по тем, что в ответе.
    'unread': unread!['count'],
  };
}

Future<Row> _ticketOf(Session db, int user, int id) async =>
    await db.row('$_personTicket WHERE t.id = @id AND t.user_id = @user', {
      'id': id,
      'user': user,
    }) ??
    (throw ApiError.notFound);

/// Новое обращение вместе с первым сообщением и фото.
Future<Row> _create(
  Pool<void> db,
  Files files,
  int user,
  Map<String, dynamic> body,
  DateTime now,
) {
  final key = body.text('key', max: 64);
  final side = body.oneOf('side', sides);
  final topic = body.oneOf('topic', _topics);
  final text = body.text('text', max: _maxText);
  final photos = body.texts('photos', maxCount: _maxPhotos, max: 32).toSet();
  final booking = body['bookingId'] == null
      ? null
      : body.integer('bookingId', min: 1, max: maxJsonId);

  return db.runTx((tx) async {
    await _lockPerson(tx, user);
    final known = await tx.row(
      'SELECT id FROM support_tickets WHERE user_id = @user AND key = @key',
      {'user': user, 'key': key},
    );
    if (known != null) {
      return {'ticket': await _ticketOf(tx, user, known['id'] as int)};
    }
    if (booking != null) {
      final own = await tx.row(
        'SELECT 1 AS yes FROM bookings WHERE id = @id AND ${side}_id = @user',
        {'id': booking, 'user': user},
      );
      if (own == null) throw ApiError.notFound;
    }
    await _checkTickets(tx, user, now);
    await _checkMessages(tx, user, now);
    final row = await tx.row(
      'INSERT INTO support_tickets '
      '(user_id, key, side, topic, booking_id, created_at) VALUES '
      '(@user, @key, @side, @topic, @booking::bigint, @now::timestamptz) '
      'RETURNING id',
      {
        'user': user,
        'key': key,
        'side': side,
        'topic': topic,
        'booking': booking,
        'now': now,
      },
    );
    final ticket = row!['id'] as int;
    final first = await _addMessage(
      tx,
      files,
      (ticket: ticket, sender: 'user', author: user, internal: false),
      key: key,
      text: text,
      now: now,
    );
    var last = first;
    for (final (index, photo) in photos.indexed) {
      last = await _addMessage(
        tx,
        files,
        (ticket: ticket, sender: 'user', author: user, internal: false),
        key: 'photo-$index',
        photo: photo,
        now: now,
      );
    }
    await tx.rows(
      'UPDATE support_tickets SET last_id = @last, waiting_id = @first '
      'WHERE id = @id',
      {'id': ticket, 'first': first, 'last': last},
    );
    return {'ticket': await _ticketOf(tx, user, ticket)};
  });
}

/// Сообщение человека. Закрытое обращение оно открывает снова, сотрудник
/// остаётся прежний.
Future<Row> _write(
  Pool<void> db,
  Files files,
  int user,
  int id,
  Map<String, dynamic> body,
  DateTime now,
) {
  final content = _contentOf(body);
  return db.runTx((tx) async {
    await _lockPerson(tx, user);
    final ticket = await _lock(tx, id, owner: user);
    var message = await _sent(tx, id, user, content.key);
    if (message == null) {
      await _checkMessages(tx, user, now);
      message = await _addMessage(
        tx,
        files,
        (ticket: id, sender: 'user', author: user, internal: false),
        key: content.key,
        text: content.text,
        photo: content.photo,
        now: now,
      );
      await tx.rows(
        "UPDATE support_tickets SET state = 'support', closed_at = NULL, "
        'closed_by = NULL, last_id = @message::bigint, '
        'waiting_id = coalesce(waiting_id, @message::bigint) WHERE id = @id',
        {'id': id, 'message': message},
      );
      if (ticket['state'] == 'closed') {
        await _addEvent(tx, id, 'reopen', now: now);
      }
    }
    return {
      'ticket': await _ticketOf(tx, user, id),
      'message': await _message(tx, message, _personMessage),
    };
  });
}

/// Запросы одного человека идут по очереди, иначе пределы не удержать.
Future<void> _lockPerson(TxSession tx, int user) => tx.rows(
  'SELECT 1 AS yes FROM users WHERE id = @id FOR NO KEY UPDATE',
  {'id': user},
);

Future<void> _checkTickets(Session db, int user, DateTime now) async {
  final settings = await Settings.load(db);
  final row = await db.row(
    'SELECT count(*) FILTER (WHERE created_at > @since::timestamptz)::int '
    "AS today, count(*) FILTER (WHERE state <> 'closed')::int AS open "
    'FROM support_tickets WHERE user_id = @user',
    {'user': user, 'since': now.subtract(const Duration(days: 1))},
  );
  final max = settings['support_open_max'];
  if (row!['open'] as int >= max) {
    throw ApiError(409, 'tooManyOpenTickets', {'max': max});
  }
  if (row['today'] as int >= settings['support_tickets_per_day']) {
    throw const ApiError(429, 'tooManyTickets');
  }
}

Future<void> _checkMessages(Session db, int user, DateTime now) async {
  final settings = await Settings.load(db);
  final row = await db.row(
    'SELECT count(*)::int AS count FROM support_messages '
    "WHERE author_id = @user AND sender = 'user' "
    'AND created_at > @since::timestamptz',
    {'user': user, 'since': now.subtract(const Duration(minutes: 1))},
  );
  if (row!['count'] as int >= settings['support_messages_per_minute']) {
    throw const ApiError(429, 'tooManyMessages');
  }
}

// ---------- Сотрудник ----------

/// Очередь обращений. Читать и писать заметки может любой сотрудник,
/// отвечать, закрывать и передавать только тот, кто взял.
///
/// Обращение самого сотрудника и обращение по записи с его участием для него
/// закрыты: `ownCase`.
void _addStaffRoutes(Router router, Pool<void> db, Files files, Clock clock) {
  const path = '/staff/support/tickets/<id|[0-9]+>';

  /// Изменение под замком обращения. Отвечает обращением целиком.
  void change(
    String name,
    Future<Row?> Function(
      TxSession tx,
      Staff staff,
      Row ticket,
      Map<String, dynamic> body,
    )
    action,
  ) => router.post('$path/$name', (Request request, String id) async {
    final staff = await requireStaff(request, db);
    final body = await readJson(request, optional: true);
    return json(
      await db.runTx((tx) async {
        final ticket = await _lockForStaff(tx, staff, _idOf(id));
        final extra = await action(tx, staff, ticket, body);
        return {'ticket': await _staffTicketOf(tx, _idOf(id)), ...?extra};
      }),
    );
  });

  router.get('/staff/support/tickets', (Request request) async {
    final staff = await requireStaff(request, db);
    final list = _lists[request.url.queryParameters['list'] ?? 'new'];
    if (list == null) throw ApiError.badRequest;
    return json(await _loadQueue(db, staff, list, queryId(request, 'before')));
  });

  router.get('/staff/support/agents', (Request request) async {
    await requireStaff(request, db);
    return json({
      'items': await db.rows(
        'SELECT s.id, s.name, s.role, (SELECT count(*)::int '
        'FROM support_tickets WHERE assignee_id = s.id '
        "AND state <> 'closed') AS open "
        'FROM active_staff s ORDER BY s.name, s.id',
      ),
    });
  });

  router.get(path, (Request request, String id) async {
    final staff = await requireStaff(request, db);
    await _checkStaffCan(db, staff, _idOf(id));
    return json(await _loadCase(db, staff, _idOf(id)));
  });

  router.get('$path/messages', (Request request, String id) async {
    final staff = await requireStaff(request, db);
    await _checkStaffCan(db, staff, _idOf(id));
    final messages = await _loadMessages(db, request, _idOf(id), _staffMessage);
    return json({'ticket': await _staffTicketOf(db, _idOf(id)), ...messages});
  });

  change('take', (tx, staff, ticket, _) async {
    if (ticket['agent'] == staff.id) return null;
    _checkOpen(ticket);
    if (ticket['agent'] != null) {
      throw ApiError(409, 'ticketTaken', {
        'name': ticket['agentName'] as String,
      });
    }
    await _assign(tx, ticket, staff.id);
    await _addEvent(
      tx,
      ticket['id'] as int,
      'take',
      staff: staff,
      now: clock(),
    );
    return null;
  });

  /// `to` null: вернуть в очередь. `note`: зачем, останется заметкой.
  change('transfer', (tx, staff, ticket, body) async {
    final id = ticket['id'] as int;
    final to = body['to'] == null
        ? null
        : body.integer('to', min: 1, max: maxJsonId);
    final note = body.text('note', max: _maxText, required: false);
    // Ответ потерялся, и приложение повторило.
    if (ticket['agent'] == to) return null;
    if (staff.role != StaffRole.admin) _checkMine(ticket, staff);
    _checkOpen(ticket);
    if (to != null) {
      final other = await findStaff(tx, to);
      if (other == null) throw ApiError.notFound;
      _checkOwn(other, ticket);
    }
    await _assign(tx, ticket, to);
    final event = await _addEvent(
      tx,
      id,
      'transfer',
      staff: staff,
      to: to,
      now: clock(),
    );
    if (note.isNotEmpty) {
      await _addMessage(
        tx,
        files,
        (ticket: id, sender: 'staff', author: staff.id, internal: true),
        key: 'transfer-$event',
        text: note,
        now: clock(),
      );
    }
    return null;
  });

  /// `seen`: последнее сообщение на экране сотрудника. Человек успел написать
  /// ещё: обращение останется ждать ответа.
  change('messages', (tx, staff, ticket, body) async {
    final id = ticket['id'] as int;
    final content = _contentOf(body);
    final seen = body.integer('seen', max: maxJsonId);
    var message = await _sent(tx, id, staff.id, content.key);
    if (message == null) {
      _checkMine(ticket, staff);
      _checkOpen(ticket);
      message = await _addMessage(
        tx,
        files,
        (ticket: id, sender: 'staff', author: staff.id, internal: false),
        key: content.key,
        text: content.text,
        photo: content.photo,
        now: clock(),
      );
      final missed = await _firstAfter(tx, id, seen);
      await tx.rows(
        'UPDATE support_tickets SET state = @state, last_id = @message::bigint, '
        'waiting_id = @missed::bigint, '
        'staff_read = greatest(staff_read, least(@seen::bigint, @message::bigint)) '
        'WHERE id = @id',
        {
          'id': id,
          'state': missed == null ? 'user' : 'support',
          'message': message,
          'missed': missed,
          'seen': seen,
        },
      );
    }
    return {'message': await _message(tx, message, _staffMessage)};
  });

  /// Заметку видят только сотрудники. Чья очередь отвечать, она не меняет.
  change('notes', (tx, staff, ticket, body) async {
    final id = ticket['id'] as int;
    final content = _contentOf(body);
    final message =
        await _sent(tx, id, staff.id, content.key) ??
        await _addMessage(
          tx,
          files,
          (ticket: id, sender: 'staff', author: staff.id, internal: true),
          key: content.key,
          text: content.text,
          photo: content.photo,
          now: clock(),
        );
    return {'message': await _message(tx, message, _staffMessage)};
  });

  change('close', (tx, staff, ticket, body) async {
    if (ticket['state'] == 'closed') return null;
    _checkMine(ticket, staff);
    final seen = body.integer('seen', max: maxJsonId);
    if (await _firstAfter(tx, ticket['id'] as int, seen) != null) {
      throw const ApiError(409, 'ticketChanged');
    }
    await _close(tx, ticket, clock(), staff: staff);
    return null;
  });

  /// Двигает только тот, кто взял: чужой взгляд прочтением не считаем.
  change('read', (tx, staff, ticket, body) async {
    final upTo = body.integer('upTo', max: maxJsonId);
    if (ticket['agent'] != staff.id) return null;
    await tx.rows(
      'UPDATE support_tickets '
      'SET staff_read = greatest(staff_read, least(@upTo::bigint, last_id)) '
      'WHERE id = @id',
      {'id': ticket['id'], 'upTo': upTo},
    );
    return null;
  });
}

/// Какие обращения показать и в каком порядке. У закрытого сотрудник
/// остаётся: по нему видно, кто отвечал.
const _lists = {
  // Ждёт дольше всех: первый.
  'new': (
    where: "t.state <> 'closed' AND a.id IS NULL",
    order: 'coalesce(t.waiting_id, t.last_id)',
    oldFirst: true,
  ),
  'mine': (
    where: "t.state <> 'closed' AND a.id = @staff",
    order: 't.last_id',
    oldFirst: false,
  ),
  'others': (
    where: "t.state <> 'closed' AND a.id <> @staff",
    order: 't.last_id',
    oldFirst: false,
  ),
  'closed': (where: "t.state = 'closed'", order: 't.last_id', oldFirst: false),
};

/// Обращение не от самого сотрудника и не о его записи.
const _notOwn = '''
  (t.user_id <> @staff AND NOT EXISTS (SELECT 1 FROM bookings o
    WHERE o.id = t.booking_id AND @staff IN (o.client_id, o.master_id)))''';

const _staffMessage = '''
  jsonb_build_object(
    'id', m.id, 'from', m.sender, 'text', m.text, 'photo', m.file,
    'at', m.created_at, 'internal', m.internal, 'key', m.key,
    'author', CASE WHEN m.sender = 'staff' AND m.author_id IS NOT NULL THEN
      jsonb_build_object('id', m.author_id, 'name',
        (SELECT name FROM staff WHERE user_id = m.author_id)) END)''';

/// Обращение для сотрудника. Телефона здесь нет: его открывают в карточке
/// человека с причиной.
const _staffTicket =
    '''
  SELECT t.id, t.side, t.topic, t.state, t.created_at AS "createdAt",
    t.closed_at AS "closedAt", t.closed_by AS "closedBy",
    jsonb_build_object('id', u.id, 'name', u.name) AS "user",
    CASE WHEN a.id IS NOT NULL THEN
      jsonb_build_object('id', a.id, 'name', a.name) END AS assignee,
    (SELECT jsonb_build_object('id', b.id, 'task', b.task,
      'startsAt', b.starts_at, 'status', b.status)
      FROM bookings b WHERE b.id = t.booking_id) AS booking,
    (SELECT created_at FROM support_messages WHERE id = t.waiting_id)
      AS "waitingSince",
    (SELECT count(*)::int FROM support_messages m WHERE m.ticket_id = t.id
      AND m.id > t.staff_read AND m.sender = 'user') AS unread,
    (SELECT $_staffMessage FROM support_messages m WHERE m.ticket_id = t.id
      ORDER BY m.id DESC LIMIT 1) AS last
  $_staffFrom''';

const _staffFrom = '''
  FROM support_tickets t
  JOIN users u ON u.id = t.user_id
  LEFT JOIN active_staff a ON a.id = t.assignee_id''';

typedef _List = ({String where, String order, bool oldFirst});

Future<Row> _loadQueue(Session db, Staff staff, _List list, int? before) async {
  final rows = await db.rows(
    'SELECT q.*, ${list.order} AS cursor FROM support_tickets t '
    'JOIN ($_staffTicket WHERE ${list.where} AND $_notOwn) q ON q.id = t.id '
    '${before == null ? '' : 'WHERE ${list.order} ${list.oldFirst ? '>' : '<'} @before '}'
    'ORDER BY cursor ${list.oldFirst ? 'ASC' : 'DESC'} LIMIT ${pageSize + 1}',
    {
      // В «новых» и «закрытых» сотрудник нужен только для [_notOwn].
      'staff': staff.id,
      'before': ?before,
    },
  );
  final counts = await supportCounts(db, staff);
  final result = page(rows, (last) => last['cursor'] as int);
  for (final item in result['items'] as List<Row>) {
    item.remove('cursor');
  }
  return {...result, 'counts': counts};
}

/// Сколько обращений ждёт: ничьих, взятых этим сотрудником, и сколько
/// сообщений в его обращениях он ещё не читал.
Future<Row> supportCounts(Session db, Staff staff) async => (await db.row(
  'SELECT count(*) FILTER (WHERE a.id IS NULL)::int AS "new", '
  'count(*) FILTER (WHERE a.id = @staff)::int AS mine, '
  'coalesce(sum((SELECT count(*) FROM support_messages m '
  'WHERE m.ticket_id = t.id AND m.id > t.staff_read '
  "AND m.sender = 'user')) FILTER (WHERE a.id = @staff), 0)::int "
  'AS "mineUnread" '
  "$_staffFrom WHERE t.state <> 'closed' AND $_notOwn",
  {'staff': staff.id},
))!;

Future<Row> _staffTicketOf(Session db, int id) async =>
    await db.row('$_staffTicket WHERE t.id = @id', {'id': id}) ??
    (throw ApiError.notFound);

/// Всё, что нужно рядом с перепиской: запись, другие обращения, история.
Future<Row> _loadCase(Session db, Staff staff, int id) async {
  final booking = await db.row(
    '''
    SELECT b.id, b.task, b.status, b.starts_at AS "startsAt",
      b.ends_at AS "endsAt",
      jsonb_build_object('id', c.id, 'name', c.name) AS client,
      jsonb_build_object('id', p.id, 'name', p.full_name) AS master,
      EXISTS (SELECT 1 FROM disputes WHERE booking_id = b.id
        AND winner IS NULL) AS "openDispute",
      EXISTS (SELECT 1 FROM work_problems WHERE booking_id = b.id
        AND winner IS NULL) AS "openProblem"
    FROM support_tickets t JOIN bookings b ON b.id = t.booking_id
    JOIN users c ON c.id = b.client_id JOIN masters p ON p.id = b.master_id
    WHERE t.id = @id
    ''',
    {'id': id},
  );
  final others = await db.rows(
    'SELECT t.id, t.topic, t.state, t.created_at AS "createdAt" '
    'FROM support_tickets t '
    'JOIN support_tickets this ON this.user_id = t.user_id '
    'WHERE this.id = @id AND t.id <> @id AND $_notOwn '
    'ORDER BY t.last_id DESC LIMIT 20',
    {'id': id, 'staff': staff.id},
  );
  final events = await db.rows(
    'SELECT e.kind, e.created_at AS at, '
    '(SELECT name FROM staff WHERE user_id = e.staff_id) AS by, '
    '(SELECT name FROM staff WHERE user_id = e.to_id) AS "to" '
    'FROM support_events e WHERE e.ticket_id = @id ORDER BY e.id',
    {'id': id},
  );
  return {
    'ticket': await _staffTicketOf(db, id),
    'booking': booking,
    'others': others,
    'events': events,
  };
}

/// Кого касается обращение: самого человека и обеих сторон записи.
void _checkOwn(Staff staff, Row ticket) => checkNotOwn(staff, [
  ticket['user'] as int,
  ticket['client'] as int?,
  ticket['master'] as int?,
]);

void _checkMine(Row ticket, Staff staff) {
  if (ticket['agent'] != staff.id) throw const ApiError(409, 'ticketNotMine');
}

void _checkOpen(Row ticket) {
  if (ticket['state'] == 'closed') throw const ApiError(409, 'ticketClosed');
}

Future<void> _checkStaffCan(Session db, Staff staff, int id) async =>
    _checkOwn(staff, await _find(db, id));

Future<Row> _lockForStaff(TxSession tx, Staff staff, int id) async {
  final ticket = await _lock(tx, id);
  _checkOwn(staff, ticket);
  return ticket;
}

/// Отдаёт обращение сотруднику [to]. Последнее сообщение человека новый
/// сотрудник ещё не читал.
Future<void> _assign(TxSession tx, Row ticket, int? to) => tx.rows(
  'UPDATE support_tickets SET assignee_id = @to::bigint, '
  'staff_read = least(staff_read, (SELECT max(id) - 1 FROM support_messages '
  "WHERE ticket_id = @id AND sender = 'user')) WHERE id = @id",
  {'id': ticket['id'], 'to': to},
);

// ---------- Общее ----------

/// Обращение для проверок. `agent`: кто взял и ещё работает.
Future<Row> _find(Session db, int id, {int? owner}) async =>
    await db.row(
      'SELECT t.id, t.state, t.user_id AS "user", a.id AS agent, '
      'a.name AS "agentName", b.client_id AS client, b.master_id AS master '
      'FROM support_tickets t '
      'LEFT JOIN active_staff a ON a.id = t.assignee_id '
      'LEFT JOIN bookings b ON b.id = t.booking_id WHERE t.id = @id '
      '${owner == null ? '' : 'AND t.user_id = @owner'}',
      {'id': id, 'owner': ?owner},
    ) ??
    (throw ApiError.notFound);

/// Запирает обращение и только потом читает: пока ждали, его могли взять.
Future<Row> _lock(TxSession tx, int id, {int? owner}) async {
  await tx.rows(
    'SELECT 1 AS yes FROM support_tickets WHERE id = @id FOR NO KEY UPDATE',
    {'id': id},
  );
  return _find(tx, id, owner: owner);
}

typedef _Content = ({String key, String text, String? photo});

/// Либо текст, либо фото.
_Content _contentOf(Map<String, dynamic> body) {
  final key = body.text('key', max: 64);
  final photo = body['photo'] == null ? null : body.text('photo', max: 32);
  final text = body.text('text', max: _maxText, required: photo == null);
  if (photo != null && text.isNotEmpty) throw ApiError.badRequest;
  return (key: key, text: text, photo: photo);
}

/// Кто и куда пишет.
typedef _Author = ({int ticket, String sender, int author, bool internal});

/// Записывает сообщение и возвращает его номер.
Future<int> _addMessage(
  TxSession tx,
  Files files,
  _Author from, {
  required String key,
  String text = '',
  String? photo,
  required DateTime now,
}) async {
  if (photo != null) {
    await files.take(tx, photo, owner: from.author, kind: PhotoKind.support);
  }
  final row = await tx.row(
    'INSERT INTO support_messages '
    '(ticket_id, sender, author_id, key, text, file, internal, created_at) '
    'VALUES (@ticket, @sender, @author, @key, @text, @file, @internal, '
    '@now::timestamptz) RETURNING id',
    {
      'ticket': from.ticket,
      'sender': from.sender,
      'author': from.author,
      'key': key,
      'text': text,
      'file': photo,
      'internal': from.internal,
      'now': now,
    },
  );
  return row!['id'] as int;
}

/// Номер сообщения, если оно с таким `key` уже дошло.
Future<int?> _sent(Session db, int ticket, int author, String key) async {
  final row = await db.row(
    'SELECT id FROM support_messages '
    'WHERE ticket_id = @ticket AND author_id = @author AND key = @key',
    {'ticket': ticket, 'author': author, 'key': key},
  );
  return row?['id'] as int?;
}

/// Первое сообщение человека, которого сотрудник на экране не видел.
Future<int?> _firstAfter(Session db, int ticket, int seen) async {
  final row = await db.row(
    'SELECT min(id) AS id FROM support_messages '
    "WHERE ticket_id = @ticket AND sender = 'user' AND id > @seen",
    {'ticket': ticket, 'seen': seen},
  );
  return row!['id'] as int?;
}

Future<Object?> _message(Session db, int id, String fields) async =>
    (await db.row(
      'SELECT $fields AS message FROM support_messages m WHERE m.id = @id',
      {'id': id},
    ))!['message'];

/// Страница сообщений. Без `before` и `after` последние.
Future<Row> _loadMessages(
  Session db,
  Request request,
  int ticket,
  String fields, {
  String where = 'true',
}) async {
  final before = queryId(request, 'before');
  final after = queryId(request, 'after');
  final rows = await db.rows(
    'SELECT $fields AS message FROM support_messages m '
    'WHERE m.ticket_id = @ticket AND $where '
    '${before == null ? '' : 'AND m.id < @before '}'
    '${after == null ? '' : 'AND m.id > @after '}'
    'ORDER BY m.id ${after == null ? 'DESC' : 'ASC'} LIMIT ${pageSize + 1}',
    {'ticket': ticket, 'before': ?before, 'after': ?after},
  );
  final result = page([
    for (final row in rows) row['message'] as Row,
  ], (last) => last['id'] as int);
  final items = result['items'] as List<Row>;
  return {
    'items': after == null ? items.reversed.toList() : items,
    'next': result['next'],
  };
}

/// Закрывает. Без [staff]: сам человек.
Future<void> _close(
  TxSession tx,
  Row ticket,
  DateTime now, {
  Staff? staff,
}) async {
  await tx.rows(
    "UPDATE support_tickets SET state = 'closed', waiting_id = NULL, "
    'closed_at = @now::timestamptz, closed_by = @by WHERE id = @id',
    {'id': ticket['id'], 'now': now, 'by': staff == null ? 'user' : 'staff'},
  );
  await _addEvent(tx, ticket['id'] as int, 'close', staff: staff, now: now);
}

Future<int> _addEvent(
  TxSession tx,
  int ticket,
  String kind, {
  Staff? staff,
  int? to,
  required DateTime now,
}) async {
  final row = await tx.row(
    'INSERT INTO support_events (ticket_id, kind, staff_id, to_id, created_at) '
    'VALUES (@ticket, @kind, @staff::bigint, @to::bigint, @now::timestamptz) '
    'RETURNING id',
    {'ticket': ticket, 'kind': kind, 'staff': staff?.id, 'to': to, 'now': now},
  );
  return row!['id'] as int;
}
