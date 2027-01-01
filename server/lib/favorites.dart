import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';

/// Избранные мастера вошедшего человека. Каждый адрес отвечает номерами всех,
/// сначала добавленные последними. Повтор того же действия не ошибка.
void addFavoriteRoutes(Router router, Pool<void> db) {
  router.get('/me/favorites', (Request request) async {
    return json(await _load(db, await requireUser(request, db)));
  });

  router.put('/me/favorites/<id|[0-9]+>', (Request request, String id) async {
    final user = await requireUser(request, db);
    final master = _id(id);
    final found = await db.row('SELECT 1 AS yes FROM masters WHERE id = @id', {
      'id': master,
    });
    if (found == null) throw ApiError.notFound;
    await db.rows(
      'INSERT INTO favorites (user_id, master_id) VALUES (@user, @master) '
      'ON CONFLICT DO NOTHING',
      {'user': user, 'master': master},
    );
    return json(await _load(db, user));
  });

  router.delete('/me/favorites/<id|[0-9]+>', (
    Request request,
    String id,
  ) async {
    final user = await requireUser(request, db);
    await db.rows(
      'DELETE FROM favorites WHERE user_id = @user AND master_id = @master',
      {'user': user, 'master': _id(id)},
    );
    return json(await _load(db, user));
  });
}

int _id(String text) => int.tryParse(text) ?? (throw ApiError.notFound);

/// Номера избранных мастеров.
Future<List<int>> _load(Session db, int user) async => [
  for (final row in await db.rows(
    'SELECT master_id FROM favorites WHERE user_id = @user '
    'ORDER BY created_at DESC, master_id DESC',
    {'user': user},
  ))
    row['master_id'] as int,
];
