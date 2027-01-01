import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'db.dart';
import 'http.dart';

/// Те же имена, что в приложении: `ReviewTag`.
const _tags = {'onTime', 'clean', 'fairPrice', 'polite', 'quality'};

/// Отзывы мастера для всех и то, из чего сложился рейтинг, для него самого.
/// Оставить отзыв можно только через запись: `/bookings/<id>/review`.
void addReviewRoutes(Router router, Pool<void> db) {
  /// Отзывы, сначала новые. `stars`: только с этой оценкой,
  /// `before`: `next` из прошлого ответа. `byStars`: сколько каких оценок.
  router.get('/masters/<id|[0-9]+>/reviews', (
    Request request,
    String id,
  ) async {
    final master = int.tryParse(id);
    final found = master == null
        ? null
        : await db.row('SELECT id FROM masters WHERE id = @id', {'id': master});
    if (found == null) throw ApiError.notFound;
    final counts = await db.rows(
      'SELECT stars, count(*)::int AS count FROM reviews r '
      'JOIN bookings b ON b.id = r.booking_id '
      'WHERE b.master_id = @id AND r.hidden_at IS NULL GROUP BY stars',
      {'id': master},
    );
    final rows = await db.rows(
      '''
      SELECT r.booking_id AS id, $reviewJson AS review
      FROM reviews r JOIN bookings b ON b.id = r.booking_id
      WHERE b.master_id = @id AND r.hidden_at IS NULL
        AND (@stars::int IS NULL OR r.stars = @stars::int)
        AND (@before::bigint IS NULL OR (r.created_at, r.booking_id) <
          (SELECT created_at, booking_id FROM reviews
            WHERE booking_id = @before::bigint))
      ORDER BY r.created_at DESC, r.booking_id DESC LIMIT ${pageSize + 1}
      ''',
      {
        'id': master,
        'stars': queryId(request, 'stars'),
        'before': queryId(request, 'before'),
      },
    );
    final result = page(rows, (row) => row['id'] as int);
    return json({
      'items': [for (final row in result['items'] as List<Row>) row['review']],
      'next': result['next'],
      'byStars': {for (final row in counts) '${row['stars']}': row['count']},
    });
  });

  /// Что повлияло на рейтинг вошедшего мастера, сначала новое.
  ///
  /// `delta`: на сколько рейтинг из-за этого выше или ниже, чем был бы без.
  /// null, если событие не считается или оно пока единственное.
  /// `multiplier`: во сколько раз отзыв весит больше или меньше обычного,
  /// у остальных событий null. `voided`: сотрудник решил не считать.
  router.get('/me/rating', (Request request) async {
    final user = await requireUser(request, db);
    final before = request.url.queryParameters['before'];
    final cursor = before == null
        ? null
        : RegExp(r'^(\d{1,18})-(\w+)$').firstMatch(before) ??
              (throw ApiError.badRequest);
    final rows = await db.rows(
      '''
      WITH mine AS (
        SELECT * FROM rating_votes WHERE master_id = @id
      ), total AS (
        SELECT sum(stars * weight) AS stars, sum(weight) AS weight
        FROM mine WHERE counted
      )
      SELECT v.booking_id AS "bookingId", v.kind, v.stars::float8 AS stars,
        v.at, v.counted, v.voided,
        CASE WHEN v.kind = 'review' THEN v.multiplier::float8 END AS multiplier, v.about, b.starts_at AS "startsAt",
        c.name AS "clientName", d.booking_id IS NOT NULL AS disputed,
        d.winner,
        CASE WHEN v.counted THEN (t.stars / nullif(t.weight, 0)
          - (t.stars - v.stars * v.weight) / nullif(t.weight - v.weight, 0)
        )::float8 END AS delta
      FROM mine v CROSS JOIN total t
      JOIN bookings b ON b.id = v.booking_id
      JOIN users c ON c.id = b.client_id
      LEFT JOIN disputes d ON d.booking_id = v.booking_id AND v.kind = 'no_show'
      WHERE @booking::bigint IS NULL OR (v.at, v.booking_id, v.kind) <
        (SELECT at, booking_id, kind FROM mine
          WHERE booking_id = @booking::bigint AND kind = @kind)
      ORDER BY v.at DESC, v.booking_id DESC, v.kind DESC
      LIMIT ${pageSize + 1}
      ''',
      {
        'id': user,
        'booking': cursor == null ? null : int.parse(cursor.group(1)!),
        'kind': cursor?.group(2),
      },
    );
    return json(page(rows, (row) => '${row['bookingId']}-${row['kind']}'));
  });
}

/// Отзыв в том виде, в каком его ждёт приложение. Для запроса из `reviews r`.
/// Видят его все, поэтому вместо суммы только `paid` и `large`. Сумма та же,
/// по которой считает вес `rating_votes`.
const reviewJson = '''
  jsonb_build_object(
      'author', (SELECT u.name FROM bookings own JOIN users u
        ON u.id = own.client_id WHERE own.id = r.booking_id),
      'authorAvatar', (SELECT u.avatar FROM bookings own JOIN users u
        ON u.id = own.client_id WHERE own.id = r.booking_id),
      'stars', r.stars, 'text', r.text, 'tags', r.tags,
      'photos', r.photos, 'at', r.created_at,
      'paid', paid_labor(r.booking_id, r.created_at) IS NOT NULL,
      'large', coalesce(paid_labor(r.booking_id, r.created_at)
        >= setting('review_large_from'), false))''';

/// Прислали тот же отзыв ещё раз.
Future<bool> isSameReview(
  Session tx,
  int booking,
  Map<String, dynamic> body,
) async {
  final sent = await tx.row(
    'SELECT stars, text FROM reviews WHERE booking_id = @id',
    {'id': booking},
  );
  return sent!['stars'] == body['stars'] &&
      sent['text'] == body.text('text', max: 1000, required: false);
}

/// Можно ли его оставить, уже проверено: заказчик, работа закончена
/// и оплачена, один раз.
Future<void> saveReview(
  Session tx,
  int booking,
  Map<String, dynamic> body,
  DateTime now,
) async {
  final tags = body.texts('tags').toSet();
  final photos = body.texts('photos');
  if (!_tags.containsAll(tags) || !images.containsAll(photos)) {
    throw ApiError.badRequest;
  }
  await tx.rows(
    '''
    INSERT INTO reviews (booking_id, stars, text, tags, photos, created_at)
    VALUES (@id, @stars, @text, @tags, @photos, @now::timestamptz)
    ''',
    {
      'id': booking,
      'stars': body.integer('stars', min: 1, max: 5),
      'text': body.text('text', max: 1000, required: false),
      'tags': textArray(tags),
      'photos': textArray(photos),
      'now': now,
    },
  );
}
