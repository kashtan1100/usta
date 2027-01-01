import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'blocks.dart';
import 'db.dart';
import 'http.dart';
import 'masters.dart';
import 'schedule.dart';
import 'visits.dart';

/// Переписки клиента и мастера, одна на пару.
///
/// Адрес называет собеседника: `/chats/master/<id>` это моя переписка
/// с мастером, `/chats/client/<id>` с клиентом, где мастер я. Вторая сторона
/// всегда вошедший человек, поэтому чужую переписку не назвать вовсе.
///
/// Клиент может написать любому мастеру. Мастер только тому, кто ему написал
/// или сделал ему запись, остальные для него notFound.
void addChatRoutes(Router router, Pool<void> db, Clock clock) {
  /// Переписки с обеих сторон, сначала свежие: до `limit` с каждой.
  router.get('/chats', (Request request) async {
    final user = await requireUser(request, db);
    final limit = (queryId(request, 'limit') ?? 50).clamp(1, 1000);
    return json(await _loadChats(db, user, limit));
  });

  for (final peer in sides) {
    final path = '/chats/$peer/<id|[0-9]+>';

    /// Без `before` и `after` последние сообщения. Внутри страницы всегда
    /// сначала старые. `next` передать туда же, null: дальше пусто.
    router.get('$path/messages', (Request request, String id) async {
      final user = await requireUser(request, db);
      final pair = ChatPair(user, peer, id);
      return json(
        await _loadMessages(
          db,
          pair,
          before: queryId(request, 'before'),
          after: queryId(request, 'after'),
        ),
      );
    });

    router.post('$path/messages', (Request request, String id) async {
      final user = await requireUser(request, db);
      final pair = ChatPair(user, peer, id);
      return json(await _send(db, pair, await readJson(request), clock()));
    });

    /// Прочитано до сообщения `upTo` включительно. Назад не сдвигается.
    router.post('$path/read', (Request request, String id) async {
      final user = await requireUser(request, db);
      final pair = ChatPair(user, peer, id);
      final upTo = (await readJson(request)).integer('upTo', max: _maxId);
      final column = '${pair.side}_read';
      final found = await db.row(
        'UPDATE chats SET $column = greatest($column, least(@upTo, last_id)) '
        'WHERE ${ChatPair.where} RETURNING id',
        {...pair.values, 'upTo': upTo},
      );
      if (found == null) throw ApiError.notFound;
      return json({'ok': true});
    });
  }
}

/// Больше в приложении на JavaScript число не точное.
const _maxId = 9007199254740991;

/// Кто с кем переписывается и с чьей стороны смотрим.
class ChatPair {
  ChatPair(this.user, String peer, String id)
    : side = peer == 'master' ? 'client' : 'master',
      other = int.tryParse(id) ?? (throw ApiError.notFound);

  final int user;
  final int other;

  /// Кто здесь я.
  final String side;

  static const where = 'client_id = @client AND master_id = @master';

  /// Кто клиент и кто мастер, для запросов.
  Map<String, Object?> get values => side == 'client'
      ? {'client': user, 'master': other}
      : {'client': other, 'master': user};

  /// Можно ли здесь писать, если переписки ещё нет.
  Future<void> check(Session db) async {
    if (user == other) throw const ApiError(409, 'ownChat');
    final found = await db.row(
      side == 'client'
          ? 'SELECT 1 AS yes FROM masters WHERE id = @other'
          : 'SELECT 1 AS yes FROM bookings '
                'WHERE client_id = @other AND master_id = @user LIMIT 1',
      {'other': other, if (side == 'master') 'user': user},
    );
    if (found == null) throw ApiError.notFound;
  }
}

/// `key` отдаём только отправителю: приложение узнаёт по нему своё.
const _messageJson = '''
  jsonb_build_object(
    'id', m.id, 'mine', m.sender_id = @user::bigint, 'text', m.text,
    'photo', m.photo, 'at', m.created_at,
    'call', (SELECT jsonb_build_object('status', l.status, 'seconds',
      coalesce(extract(epoch FROM l.ended_at - l.connected_at)::int, 0))
      FROM calls l WHERE l.id = m.call_id),
    'key', CASE WHEN m.sender_id = @user::bigint THEN m.key END)''';

/// Переписка для приложения. Телефона и адреса здесь быть не должно.
const _select =
    '''
  SELECT c.id, s.side, c.master_id AS "masterId", p.full_name AS "masterName",
    (SELECT avatar FROM users WHERE id = c.master_id) AS "masterAvatar",
    c.client_id AS "clientId", u.name AS "clientName",
    u.avatar AS "clientAvatar",
    (SELECT $workJson FROM works WHERE id = c.work_id
      AND (hidden_at IS NULL OR s.side = 'master')) AS work,
    (SELECT $_messageJson FROM messages m WHERE m.id = c.last_id) AS last,
    (SELECT count(*)::int FROM messages m
      WHERE m.chat_id = c.id AND m.id > s.read AND NOT m.silent
        AND m.sender_id <> @user::bigint) AS unread
  FROM chats c
  JOIN masters p ON p.id = c.master_id
  JOIN users u ON u.id = c.client_id
  CROSS JOIN LATERAL (SELECT
    CASE WHEN c.client_id = @user::bigint THEN 'client' ELSE 'master' END AS side,
    CASE WHEN c.client_id = @user::bigint
      THEN c.client_read ELSE c.master_read END AS read) s
''';

/// Список переписок, сначала с новыми сообщениями.
Future<Row> _loadChats(Session db, int user, int limit) async {
  final items = <Row>[];
  final more = <String, bool>{};
  final unread = <String, int>{};
  for (final side in sides) {
    final rows = await db.rows(
      '$_select WHERE c.${side}_id = @user::bigint '
      'ORDER BY c.last_id DESC LIMIT @limit',
      {'user': user, 'limit': limit + 1},
    );
    items.addAll(rows.take(limit));
    more[side] = rows.length > limit;
    // По всем перепискам, а не только по тем, что в ответе.
    final total = await db.row(
      'SELECT count(*)::int AS count FROM chats c '
      'JOIN messages m ON m.chat_id = c.id AND m.id > c.${side}_read '
      'WHERE c.${side}_id = @user AND m.sender_id <> @user AND NOT m.silent',
      {'user': user},
    );
    unread[side] = total!['count'] as int;
  }
  return {'items': items, 'more': more, 'unread': unread};
}

/// Одна переписка без сообщений. null, если её ещё нет.
Future<Row?> _loadChat(Session db, ChatPair pair) => db.row(
  '$_select WHERE c.client_id = @client AND c.master_id = @master',
  {...pair.values, 'user': pair.user},
);

/// Сообщения одной переписки, страницей.
Future<Row> _loadMessages(
  Session db,
  ChatPair pair, {
  required int? before,
  required int? after,
}) async {
  final chat = await _loadChat(db, pair);
  if (chat == null) {
    await pair.check(db);
    return {'chat': null, 'items': const <Row>[], 'next': null};
  }
  final rows = await db.rows(
    'SELECT $_messageJson AS message FROM messages m WHERE m.chat_id = @chat '
    '${before == null ? '' : 'AND m.id < @before '}'
    '${after == null ? '' : 'AND m.id > @after '}'
    'ORDER BY m.id ${after == null ? 'DESC' : 'ASC'} LIMIT ${pageSize + 1}',
    {'user': pair.user, 'chat': chat['id'], 'before': ?before, 'after': ?after},
  );
  final result = page([
    for (final row in rows) row['message'] as Row,
  ], (last) => last['id'] as int);
  final items = result['items'] as List<Row>;
  return {
    'chat': chat,
    'items': after == null ? items.reversed.toList() : items,
    'next': result['next'],
  };
}

/// Переписка этих двоих для сотрудника: кто написал, видно по `side`.
/// Ничего не читает за них. Права проверяет тот, кто зовёт.
Future<Row> loadPairMessages(
  Session db, {
  required int client,
  required int master,
  required int? before,
}) async {
  final result = page(
    await db.rows(
      '''
      SELECT m.id, CASE WHEN m.sender_id = c.client_id THEN 'client'
          ELSE 'master' END AS side, m.text, m.photo, m.created_at AS at,
        (SELECT jsonb_build_object('status', l.status, 'seconds',
            coalesce(extract(epoch FROM l.ended_at - l.connected_at)::int, 0))
          FROM calls l WHERE l.id = m.call_id) AS call
      FROM messages m JOIN chats c ON c.id = m.chat_id
      WHERE c.client_id = @client AND c.master_id = @master
        AND (@before::bigint IS NULL OR m.id < @before::bigint)
      ORDER BY m.id DESC LIMIT ${pageSize + 1}
      ''',
      {'client': client, 'master': master, 'before': before},
    ),
    (row) => row['id'] as int,
  );
  return {
    'items': (result['items'] as List<Row>).reversed.toList(),
    'next': result['next'],
  };
}

/// Отправляет и отвечает перепиской и этим сообщением. Повтор с тем же `key`
/// отвечает тем, что уже записано.
Future<Row> _send(
  Pool<void> db,
  ChatPair pair,
  Map<String, dynamic> body,
  DateTime now,
) async {
  final key = body.text('key', max: 64);
  final photo = body['photo'] == null ? null : body.oneOf('photo', images);
  final text = body.text('text', max: 4000, required: photo == null);
  final work = body['workId'] == null ? null : body.integer('workId', min: 1);
  // Рисунок и подпись это два сообщения.
  if (photo != null && text.isNotEmpty) throw ApiError.badRequest;

  return db.runTx((tx) async {
    // Сообщения одного человека идут по очереди, иначе предел не удержать.
    await tx.rows(
      'SELECT 1 AS yes FROM users WHERE id = @id FOR NO KEY UPDATE',
      {'id': pair.user},
    );
    var chat = await tx.row(
      'SELECT id FROM chats WHERE ${ChatPair.where} FOR NO KEY UPDATE',
      pair.values,
    );
    Future<Row?> sent() => tx.row(
      'SELECT m.id FROM messages m WHERE m.chat_id = @chat '
      'AND m.sender_id = @user AND m.key = @key',
      {'chat': chat!['id'], 'user': pair.user, 'key': key},
    );

    var message = chat == null ? null : await sent();
    if (message == null) {
      if (chat == null) await pair.check(tx);
      await checkReachable(tx, pair.other, now);
      // И себя ещё раз: могли заблокировать, пока ждали свою строку.
      await checkReachable(tx, pair.user, now);
      if (work != null) {
        final own = await tx.row(
          'SELECT 1 AS yes FROM works WHERE id = @id AND master_id = @master '
          'AND hidden_at IS NULL',
          {'id': work, 'master': pair.values['master']},
        );
        if (own == null) throw ApiError.badRequest;
      }
      await _checkMessages(tx, pair.user, now);
      if (chat == null) await checkNewChats(tx, pair.user, now);
      // Оба могли написать друг другу первыми в одну секунду.
      chat = await tx.row(
        'INSERT INTO chats (client_id, master_id, work_id, created_by, '
        'created_at) '
        'VALUES (@client, @master, @work, @user, @now::timestamptz) '
        'ON CONFLICT (client_id, master_id) DO UPDATE '
        'SET work_id = coalesce(excluded.work_id, chats.work_id) '
        'RETURNING id',
        {...pair.values, 'work': work, 'user': pair.user, 'now': now},
      );
      message = await tx.row(
        'INSERT INTO messages (chat_id, sender_id, key, text, photo, '
        'created_at) '
        'VALUES (@chat, @user, @key, @text, @photo, @now::timestamptz) '
        'RETURNING id',
        {
          'chat': chat!['id'],
          'user': pair.user,
          'key': key,
          'text': text,
          'photo': photo,
          'now': now,
        },
      );
      await tx.rows('UPDATE chats SET last_id = @message WHERE id = @chat', {
        'chat': chat['id'],
        'message': message!['id'],
      });
    }
    final row = await tx.row(
      'SELECT $_messageJson AS message FROM messages m WHERE m.id = @id',
      {'id': message['id'], 'user': pair.user},
    );
    return {'chat': await _loadChat(tx, pair), 'message': row!['message']};
  });
}

/// Строка о закончившемся звонке [call]. Переписки ещё не было: начинает её.
/// [silent]: второй о звонке знает, непрочитанным не считать.
Future<void> addCallMessage(
  Session db,
  ChatPair pair,
  int call,
  DateTime now, {
  required bool silent,
}) async {
  // Строка переписки занята до конца транзакции: номера идут по порядку.
  final chat = await db.row(
    'INSERT INTO chats (client_id, master_id, created_by, created_at) '
    'VALUES (@client, @master, @user, @now::timestamptz) '
    'ON CONFLICT (client_id, master_id) DO UPDATE '
    'SET work_id = chats.work_id RETURNING id',
    {...pair.values, 'user': pair.user, 'now': now},
  );
  await db.rows(
    'WITH added AS (INSERT INTO messages '
    '(chat_id, sender_id, key, call_id, silent, created_at) '
    'VALUES (@chat, @user, @key, @call, @silent, @now::timestamptz) '
    'RETURNING id) '
    'UPDATE chats SET last_id = added.id FROM added WHERE chats.id = @chat',
    {
      'chat': chat!['id'],
      'user': pair.user,
      'key': 'call-$call',
      'call': call,
      'silent': silent,
      'now': now,
    },
  );
}

/// Не слишком ли часто человек пишет.
Future<void> _checkMessages(Session db, int user, DateTime now) async {
  final settings = await Settings.load(db);
  final sent = await db.row(
    'SELECT count(*)::int AS count FROM messages WHERE sender_id = @user '
    'AND call_id IS NULL AND created_at > @since::timestamptz',
    {'user': user, 'since': now.subtract(const Duration(minutes: 1))},
  );
  if (sent!['count'] as int >= settings['messages_per_minute']) {
    throw const ApiError(429, 'tooManyMessages');
  }
}

/// Скольким новым людям можно написать или позвонить за сутки.
Future<void> checkNewChats(Session db, int user, DateTime now) async {
  final settings = await Settings.load(db);
  final started = await db.row(
    'SELECT count(*)::int AS count FROM chats '
    'WHERE created_by = @user AND created_at > @since::timestamptz',
    {'user': user, 'since': now.subtract(const Duration(days: 1))},
  );
  if (started!['count'] as int >= settings['new_chats_per_day']) {
    throw const ApiError(429, 'tooManyChats');
  }
}
