import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'auth.dart';
import 'config.dart';
import 'google.dart';
import 'http.dart';
import 'logins.dart';
import 'masters.dart';
import 'sms.dart';
import 'telegram.dart';

/// Все адреса сервера. Новый раздел: свой файл в `lib` и строка здесь.
///
/// [telegram] запускает тот, кто его создал. [sms] и [google] нужны тестам.
Handler createHandler(
  Pool<void> db,
  Config config, {
  TelegramBot? telegram,
  SmsSender? sms,
  GoogleLogin? google,
}) {
  final logins = Logins(db);
  final router = Router(notFoundHandler: (_) => throw ApiError.notFound);
  router.get('/health', (_) async {
    await db.execute('SELECT 1');
    return json({'ok': true});
  });
  addMasterRoutes(router, db);
  addAccountRoutes(router, db);
  addAuthRoutes(
    router,
    logins,
    config,
    sms: sms ?? smsFrom(config),
    telegram: telegram,
    google: google ?? GoogleLogin(config, logins),
  );
  return const Pipeline()
      .addMiddleware(apiMiddleware())
      .addHandler(router.call);
}
