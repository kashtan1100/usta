import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'config.dart';
import 'http.dart';
import 'masters.dart';

/// Все адреса сервера. Новый раздел: свой файл в `lib` и строка здесь.
Handler createHandler(Pool<void> db, Config config) {
  final router = Router(notFoundHandler: (_) => throw ApiError.notFound);
  router.get('/health', (_) async {
    await db.execute('SELECT 1');
    return json({'ok': true});
  });
  addMasterRoutes(router, db);
  return const Pipeline()
      .addMiddleware(apiMiddleware())
      .addHandler(router.call);
}
