import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';
import 'reviews.dart';
import 'schedule.dart';
import 'zones.dart';

/// Каталог мастеров. Рейтинг всегда из `master_ratings`, его никто не правит.
void addMasterRoutes(Router router, Session db, Clock clock) {
  // Без работ мастер в каталоге не виден.
  router.get('/masters', (_) async => json(await loadMasters(db, clock())));

  router.get('/masters/<id|[0-9]+>', (_, String id) async {
    final found = await loadMasters(db, clock(), id: int.parse(id));
    if (found.isEmpty) throw ApiError.notFound;
    return json(found.single);
  });
}

/// Мастера с работами, рейтингом и последними отзывами.
/// С [id] один мастер, даже если работ у него ещё нет.
///
/// Точка на карте у всех округлена до километра: мастер мог отметить свой дом.
/// [exact]: как отметил, только для него самого.
Future<List<Row>> loadMasters(
  Session db,
  DateTime now, {
  int? id,
  bool exact = false,
}) async {
  final masters = await _loadMasters(db, id, now, exact: exact);
  final free = await freeThisWeek(db, [
    for (final master in masters) master['id'] as int,
  ], now);
  return [
    for (final master in masters)
      {
        ...master,
        'freeThisWeek':
            free.contains(master['id']) && !(master['paused'] as bool),
      },
  ];
}

/// Работа в том виде, в каком её ждёт приложение. Для запроса из `works`.
const workJson = '''
  jsonb_build_object(
      'id', id, 'title', title, 'category', category, 'image', image,
      'before', before, 'morePhotos', more_photos, 'termHours', term_hours,
      'price', price, 'place', place, 'done', done
    )''';

/// `listGroup`: сначала все из группы 0, потом 1, потом 2, как бы ни
/// сортировало приложение. Почему мастер ниже, клиенту не говорим.
Future<List<Row>> _loadMasters(
  Session db,
  int? id,
  DateTime now, {
  required bool exact,
}) => db.rows(
  '''
  SELECT m.id, m.full_name AS name,
         (SELECT avatar FROM users WHERE id = m.id) AS avatar,
         m.trades, m.other_trade AS "otherTrade",
         m.experience, m.districts, m.price_from AS "priceFrom", m.about,
         m.hour_price AS "hourPrice",
         m.search_words AS "searchWords",
         CASE WHEN m.lat IS NULL THEN NULL
              WHEN @exact::boolean THEN jsonb_build_object('lat', m.lat, 'lng', m.lng)
              ELSE rough_point(m.lat, m.lng) END AS point,
         $zonesJson AS zones, m.near_km AS "nearKm",
         m.only_zone AS "onlyZone",
         coalesce(nullif(m.cover, ''), w.items -> 0 ->> 'image', '') AS cover,
         r.rating, coalesce(r.reviews, 0) AS "reviewsCount",
         coalesce(r.on_time, 0) AS "onTime", coalesce(r.late, 0) AS late,
         coalesce(r.no_show, 0) AS "noShow",
         coalesce(r.no_answer, 0) AS "noAnswer",
         (SELECT count(*)::int FROM bookings
           WHERE master_id = m.id AND status = 'done') AS "doneCount",
         (SELECT count(*)::int FROM disputes d
           JOIN bookings b ON b.id = d.booking_id
           WHERE b.master_id = m.id AND d.winner IS NULL) AS "openDisputes",
         q.accepts_of_10 AS "acceptsOf10",
         -- Заблокирован: для клиента это та же пауза, сам он видит правду.
         q.paused_until IS NOT NULL OR NOT @exact::boolean
           AND current_block(m.id, @now::timestamptz) IS NOT NULL AS paused,
         CASE WHEN q.paused_until IS NOT NULL THEN 2
              WHEN q.level IN ('lowered', 'paused') THEN 1
              ELSE 0 END AS "listGroup",
         coalesce(w.items, '[]') AS works, coalesce(v.items, '[]') AS reviews
  FROM masters m
  LEFT JOIN master_ratings r ON r.master_id = m.id
  JOIN master_reliability(@now::timestamptz, @id::bigint) q ON q.master_id = m.id
  LEFT JOIN LATERAL (
    -- Спрятанную сотрудником работу видит только сам мастер.
    SELECT jsonb_agg($workJson || CASE WHEN @exact::boolean
        THEN jsonb_build_object('hidden', hidden_at IS NOT NULL)
        ELSE '{}' END ORDER BY created_at DESC, id DESC) AS items
    FROM works WHERE master_id = m.id
      AND (@exact::boolean OR hidden_at IS NULL)
  ) w ON true
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(item) AS items FROM (
      SELECT $reviewJson AS item
      FROM reviews r
      JOIN bookings b ON b.id = r.booking_id
      WHERE b.master_id = m.id AND r.hidden_at IS NULL
      ORDER BY (r.text <> '') DESC, r.created_at DESC LIMIT 20
    ) latest
  ) v ON true
  WHERE CASE WHEN @id::bigint IS NULL THEN w.items IS NOT NULL
               AND current_block(m.id, @now::timestamptz) IS NULL
             ELSE m.id = @id::bigint END
  ORDER BY "listGroup", r.rating DESC NULLS LAST, m.id
  ''',
  {'id': id, 'exact': exact, 'now': now},
);
