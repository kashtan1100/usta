import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'config.dart';
import 'google.dart';
import 'http.dart';
import 'login_texts.dart';
import 'logins.dart';
import 'schedule.dart';
import 'sms.dart';
import 'staff.dart';
import 'telegram.dart';

/// Номер без +998: девять цифр.
final _phone = RegExp(r'^\d{9}$');
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// Вход: начать, ввести код, привязать ещё один способ, выйти.
void addAuthRoutes(
  Router router,
  Logins logins,
  Config config, {
  required SmsSender? sms,
  required TelegramBot? telegram,
  required GoogleLogin google,
  required Clock clock,
}) {
  final db = logins.db;
  bool isReady(String provider) => switch (provider) {
    'phone' => config.isDev || sms != null,
    'telegram' => telegram?.isReady ?? false,
    'google' => google.isReady,
    _ => throw ApiError.badRequest,
  };

  /// Код из приложения. Неверный даёт ошибку.
  Future<Identity> check(Map<String, dynamic> body) {
    final id = body.text('loginId');
    if (!_uuid.hasMatch(id)) throw ApiError.badRequest;
    return logins.check(id, body.text('code', max: 10));
  }

  // Какие способы входа подключены.
  router.get('/auth/methods', (Request request) {
    // Google подключён, но отсюда до него не дойти.
    final isElsewhere = google.isReady && !GoogleLogin.isSameComputer(request);
    return json({
      for (final provider in ['phone', 'telegram', 'google'])
        provider: isReady(provider),
      if (isElsewhere) ...{
        'google': false,
        'onComputer': ['google'],
      },
    });
  });

  router.post('/auth/start', (Request request) async {
    final body = await readJson(request);
    final provider = body.text('provider');
    if (!isReady(provider)) throw const ApiError(503, 'methodOff');

    if (provider == 'phone') {
      final phone = body.text('phone');
      if (!_phone.hasMatch(phone)) throw ApiError.badRequest;
      // Сервер открыт в сеть: код сотрудника в ответе отдал бы панель любому,
      // кто в ней и знает номер. Поэтому он виден только в окне сервера.
      final isHidden =
          config.isDev &&
          config.isOpenToNetwork &&
          await isStaffPhone(db, phone);
      final (:id, :code) = await logins.startPhone(
        phone,
        dailyLimit: !config.isDev || isHidden,
      );
      if (isHidden) stdout.writeln('Код сотрудника $phone: $code');
      if (!config.isDev) {
        try {
          await sms!(phone, 'Код для входа в Usta: $code');
        } catch (_) {
          await logins.forget(id);
          rethrow;
        }
      }
      return json({
        'loginId': id,
        'wait': Logins.resendSeconds,
        // Только в тестовом режиме, иначе войти можно за кого угодно.
        if (config.isDev && !isHidden) 'devCode': code,
      });
    }

    if (provider == 'google' && !GoogleLogin.isSameComputer(request)) {
      throw const ApiError(503, 'methodOnComputer');
    }
    final (:id, :state, :verifier) = await logins.startExternal(
      provider,
      texts: LoginTexts.of(body['lang']),
    );
    return json({
      'loginId': id,
      'url': provider == 'telegram'
          ? telegram!.link(state)
          : google.link(state, verifier),
    });
  });

  router.get(GoogleLogin.callbackPath, google.callback);

  router.post('/auth/verify', (Request request) async {
    final body = await readJson(request);
    final role = body['role'] == null ? null : body.oneOf('role', roles);
    final (:token, :user) = await logins.signIn(await check(body), role);
    return json({'token': token, 'me': await loadMe(db, user, clock())});
  });

  router.post('/auth/link', (Request request) async {
    final user = await requireUser(request, db);
    await logins.link(user, await check(await readJson(request)));
    return json(await loadMe(db, user, clock()));
  });

  router.post('/auth/signout', (Request request) async {
    await signOut(request, db);
    return json({'ok': true});
  });
}
