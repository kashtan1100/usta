import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';

import 'config.dart';
import 'logins.dart';

/// Вход через Google: браузер уходит на страницу Google и возвращается
/// на [callbackPath], там человек видит код для приложения.
class GoogleLogin {
  GoogleLogin(this._config, this._logins, {http.Client? client})
    : _client = client ?? http.Client();

  final Config _config;
  final Logins _logins;
  final http.Client _client;

  static const callbackPath = '/auth/google/callback';

  /// Ключи Google есть в `.env`. Без них кнопка входа закрыта.
  bool get isReady =>
      _config.googleClientId != null && _config.googleClientSecret != null;

  /// Такой же адрес надо вписать в Google Cloud Console.
  String get _redirectUri => 'http://localhost:${_config.port}$callbackPath';

  /// Страница Google, которую открыть человеку.
  String link(String state, String verifier) =>
      Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': _config.googleClientId,
        'redirect_uri': _redirectUri,
        'response_type': 'code',
        'scope': 'openid email profile',
        'state': state,
        'code_challenge': base64Url
            .encode(sha256.convert(ascii.encode(verifier)).bytes)
            .replaceAll('=', ''),
        'code_challenge_method': 'S256',
        'prompt': 'select_account',
      }).toString();

  /// Google вернул человека на наш сервер.
  Future<Response> callback(Request request) async {
    final query = request.url.queryParameters;
    final login = await _logins.takeGoogle(query['state'] ?? '');
    if (login == null) {
      return _page(
        'Ссылка устарела',
        'Вернитесь в приложение и нажмите «Google» ещё раз.',
      );
    }
    final code = query['code'];
    if (code == null) {
      return _page(
        'Вход отменён',
        'Вернитесь в приложение и выберите способ входа.',
      );
    }
    try {
      final who = await _exchange(code, login.verifier);
      return _page(
        'Код для входа в Usta',
        'Введите его в приложении, он действует 5 минут. Никому не сообщайте '
            'код. Если вы не входили в Usta, закройте страницу.',
        code: await _logins.confirmGoogle(login.id, who),
      );
    } catch (error) {
      // Текст ошибки может содержать ответ Google, в журнал только вид.
      stderr.writeln(
        'Google: вход не удался, '
        '${error is _GoogleError ? error.text : error.runtimeType}',
      );
      return _page(
        'Не получилось войти',
        'Вернитесь в приложение и нажмите «Google» ещё раз.',
      );
    }
  }

  /// Меняет одноразовый код от Google на то, кто вошёл.
  Future<Identity> _exchange(String code, String verifier) async {
    final response = await _client
        .post(
          Uri.https('oauth2.googleapis.com', '/token'),
          body: {
            'client_id': _config.googleClientId,
            'client_secret': _config.googleClientSecret,
            'code': code,
            'code_verifier': verifier,
            'grant_type': 'authorization_code',
            'redirect_uri': _redirectUri,
          },
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw _GoogleError('ответ ${response.statusCode}');
    }
    final token = jsonDecode(response.body)['id_token'] as String;
    // Подпись не проверяем: ответ пришёл напрямую от Google по https.
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(token.split('.')[1]))),
    ) as Map<String, dynamic>;
    final issuer = claims['iss'];
    final expires = DateTime.fromMillisecondsSinceEpoch(
      (claims['exp'] as num).toInt() * 1000,
    );
    if (claims['aud'] != _config.googleClientId ||
        (issuer != 'https://accounts.google.com' &&
            issuer != 'accounts.google.com') ||
        expires.isBefore(DateTime.now())) {
      throw const _GoogleError('ответ не для этого приложения');
    }
    final name = claims['name'] as String? ?? '';
    return (
      provider: 'google',
      subject: claims['sub'] as String,
      display: claims['email'] as String? ?? name,
      name: name,
    );
  }
}

/// Google отказал. Текст только для журнала сервера.
class _GoogleError implements Exception {
  const _GoogleError(this.text);

  final String text;
}

/// Страница в браузере. Тексты только наши, чужих данных на ней нет.
Response _page(String title, String text, {String? code}) => Response.ok(
  '''
<!doctype html>
<html lang="ru">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Usta</title>
<style>
  body { margin: 0; min-height: 100vh; display: grid; place-items: center;
    background: #F4F5F1; color: #223031; font: 16px/24px Inter, system-ui, sans-serif; }
  main { box-sizing: border-box; width: min(100% - 32px, 400px); padding: 28px;
    background: #fff; border-radius: 18px; text-align: center; }
  h1 { margin: 0 0 12px; font-size: 22px; line-height: 28px; }
  p { margin: 0; color: #566769; }
  .code { margin: 0 0 12px; color: #35706F; font-size: 48px; line-height: 60px;
    font-weight: 700; letter-spacing: 8px; }
</style>
<main>
  <h1>$title</h1>
  ${code == null ? '' : '<p class="code">$code</p>'}
  <p>$text</p>
</main>
</html>
''',
  headers: {
    'content-type': 'text/html; charset=utf-8',
    'cache-control': 'no-store',
    'referrer-policy': 'no-referrer',
    'x-frame-options': 'DENY',
    'content-security-policy':
        "default-src 'none'; style-src 'unsafe-inline'; "
        "frame-ancestors 'none'",
  },
);
