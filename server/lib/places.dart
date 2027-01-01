import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';

/// Больше мест одному человеку не нужно, а базу можно было бы забить.
const maxPlaces = 20;

/// Свои места: «Дом», «Работа». Чужого места для человека просто нет,
/// поэтому ответ notFound.
///
/// Каждый адрес отвечает всеми местами. Первое то, что выбрали последним.
void addPlaceRoutes(Router router, Pool<void> db) {
  router.get('/me/places', (Request request) async {
    return json(await _load(db, await requireUser(request, db)));
  });

  // Новое место сразу выбрано. Точно такое же второй раз не добавляем:
  // приложение могло не дождаться ответа и повторить.
  router.post('/me/places', (Request request) async {
    final user = await requireUser(request, db);
    final place = _read(await readJson(request));
    await db.runTx((tx) async {
      // Добавления одного человека идут по очереди, иначе предел не удержать.
      await tx.rows(
        'SELECT 1 AS yes FROM users WHERE id = @id FOR NO KEY UPDATE',
        {'id': user},
      );
      final same = await tx.row(
        '''
        UPDATE places SET used_at = clock_timestamp()
        WHERE id = (SELECT min(id) FROM places WHERE user_id = @user
          AND title = @title AND address = @address AND details = @details
          AND lat IS NOT DISTINCT FROM @lat::float8
          AND lng IS NOT DISTINCT FROM @lng::float8)
        RETURNING id
        ''',
        {...place, 'user': user},
      );
      if (same != null) return;
      final count = await tx.row(
        'SELECT count(*)::int AS count FROM places WHERE user_id = @user',
        {'user': user},
      );
      if (count!['count'] as int >= maxPlaces) {
        throw const ApiError(409, 'tooManyPlaces');
      }
      await tx.rows(
        '''
        INSERT INTO places (user_id, title, address, details, lat, lng, used_at)
        VALUES (@user, @title, @address, @details, @lat::float8, @lng::float8,
          clock_timestamp())
        ''',
        {...place, 'user': user},
      );
    });
    return json(await _load(db, user));
  });

  router.put('/me/places/<id|[0-9]+>', (Request request, String id) async {
    final user = await requireUser(request, db);
    final place = _read(await readJson(request));
    await _own(db, user, id, '''
      UPDATE places SET title = @title, address = @address,
        details = @details, lat = @lat::float8, lng = @lng::float8
      ''', place);
    return json(await _load(db, user));
  });

  router.post('/me/places/<id|[0-9]+>/use', (Request request, String id) async {
    final user = await requireUser(request, db);
    await _own(db, user, id, 'UPDATE places SET used_at = clock_timestamp()');
    return json(await _load(db, user));
  });

  router.delete('/me/places/<id|[0-9]+>', (Request request, String id) async {
    final user = await requireUser(request, db);
    await _own(db, user, id, 'DELETE FROM places');
    return json(await _load(db, user));
  });
}

/// Место из запроса, проверенное.
Row _read(Map<String, dynamic> body) {
  final point = body.point();
  return {
    'title': body.text('title', max: 40, required: false),
    'address': body.text('address', max: 150),
    'details': body.text('details', max: 100, required: false),
    'lat': point?.lat,
    'lng': point?.lng,
  };
}

/// [change] только над своим местом [id].
Future<void> _own(
  Session db,
  int user,
  String id,
  String change, [
  Row values = const {},
]) async {
  final changed = await db.row(
    '$change WHERE id = @id AND user_id = @user RETURNING id',
    {
      ...values,
      'id': int.tryParse(id) ?? (throw ApiError.notFound),
      'user': user,
    },
  );
  if (changed == null) throw ApiError.notFound;
}

/// Места человека, выбранное первым.
Future<List<Row>> _load(Session db, int user) => db.rows(
  'SELECT id, title, address, details, lat, lng FROM places '
  'WHERE user_id = @user ORDER BY used_at DESC, id DESC',
  {'user': user},
);
