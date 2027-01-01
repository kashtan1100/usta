import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';

import 'config.dart';
import 'login_texts.dart';
import 'logins.dart';

/// Вход через Google: браузер уходит на страницу Google и возвращается
/// на [callbackPath], там человек видит код для приложения.
class GoogleLogin {
  GoogleLogin(
    this._config,
    this._logins, {
    http.Client? client,
    void Function(String line)? log,
  }) : _client = client ?? http.Client(),
       _log = log ?? stderr.writeln;

  final Config _config;
  final Logins _logins;
  final http.Client _client;
  final void Function(String line) _log;

  /// Google ответил, что ключи не его.
  bool _isRejected = false;

  static const callbackPath = '/auth/google/callback';

  /// Ключи Google есть в `.env` и подходят. Иначе кнопка входа закрыта.
  bool get isReady =>
      _config.googleClientId != null &&
      _config.googleClientSecret != null &&
      !_isRejected;

  /// Приложение открыто там же, где работает сервер. Google возвращает
  /// браузер только на localhost (адрес вида 192.168… он не принимает), а на
  /// телефоне localhost это сам телефон.
  static bool isSameComputer(Request request) =>
      const {'localhost', '127.0.0.1'}.contains(request.requestedUri.host);

  /// Проверяет ключи при запуске: меняет заведомо неверный код. Ключи верны,
  /// если Google ругается только на код. Нет связи: пробует снова.
  Future<void> check({
    Duration retryDelay = const Duration(seconds: 30),
  }) async {
    final missing = [
      if (_config.googleClientId == null) 'GOOGLE_CLIENT_ID',
      if (_config.googleClientSecret == null) 'GOOGLE_CLIENT_SECRET',
    ];
    if (missing.length == 2) return;
    if (missing.isNotEmpty) {
      _log('Google: в server/.env не хватает ${missing.single}');
      return;
    }
    while (true) {
      try {
        await _token('check', 'check');
      } on _GoogleError catch (error) {
        _log(
          error.code == 'invalid_grant'
              ? 'Google: вход работает'
              : 'Google: ${error.advice(_redirectUri)}',
        );
        return;
      } catch (_) {
        await Future<void>.delayed(retryDelay);
      }
    }
  }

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
    final state = query['state'] ?? '';
    final texts = Logins.textsOf(state);
    final login = await _logins.takeGoogle(state);
    if (login == null) return _page(texts, texts.oldTitle, texts.again);
    final code = query['code'];
    if (code == null) {
      final error = query['error'];
      if (error == 'access_denied') {
        return _page(texts, texts.cancelled, texts.again);
      }
      // Чужой текст в окно не пускаем: адрес может открыть кто угодно.
      _log('Google: вход не удался, страница Google вернула отказ');
      return _page(texts, texts.failed, texts.again);
    }
    try {
      final who = await _exchange(code, login.verifier);
      return _page(
        texts,
        texts.codeTitle,
        '${texts.enter} ${texts.secret}',
        code: await _logins.confirmGoogle(login.id, who),
      );
    } catch (error) {
      // Текст ошибки может содержать ответ Google, в журнал только вид.
      _log(switch (error) {
        _GoogleError() => 'Google: ${error.advice(_redirectUri)}',
        _ => 'Google: вход не удался, ${error.runtimeType}',
      });
      return _page(texts, texts.failed, texts.again);
    }
  }

  /// Ответ Google на одноразовый код.
  Future<Map<String, dynamic>> _token(String code, String verifier) async {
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
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) return json;
    final error = _GoogleError('${json['error'] ?? response.statusCode}');
    if (error.isBadKey) _isRejected = true;
    throw error;
  }

  /// Меняет одноразовый код от Google на то, кто вошёл.
  Future<Identity> _exchange(String code, String verifier) async {
    final token = (await _token(code, verifier))['id_token'] as String;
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
  const _GoogleError(this.code);

  /// Код Google, например `invalid_client`, или наше пояснение.
  final String code;

  bool get isBadKey =>
      const {'invalid_client', 'unauthorized_client'}.contains(code);

  /// Что случилось и что сделать.
  String advice(String redirectUri) => switch (code) {
    _ when isBadKey =>
      'ключи не подошли. Проверьте GOOGLE_CLIENT_ID и GOOGLE_CLIENT_SECRET '
          'в server/.env и запустите сервер снова',
    'redirect_uri_mismatch' =>
      'добавьте в Google Cloud Console адрес возврата $redirectUri',
    _ => 'вход не удался, $code',
  };
}

/// Копирует код. На странице он один, в правилах безопасности его отпечаток.
const _copyScript =
    "var b=document.querySelector('button');"
    "b.onclick=function(){navigator.clipboard.writeText("
    "document.querySelector('.code').textContent)"
    '.then(function(){b.textContent=b.dataset.done})}';
final _copyHash = base64.encode(sha256.convert(utf8.encode(_copyScript)).bytes);

/// Страница в браузере. Тексты только наши, чужих данных на ней нет.
Response _page(LoginTexts texts, String title, String text, {String? code}) =>
    Response.ok(
      '''
<!doctype html>
<html lang="${texts.page}">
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
    font-weight: 700; letter-spacing: 8px; user-select: all; }
  button { width: 100%; min-height: 52px; margin: 0 0 16px; border: 0;
    border-radius: 14px; background: #35706F; color: #fff; cursor: pointer;
    font: 600 16px/24px Inter, system-ui, sans-serif; }
</style>
<main>
  <h1>$title</h1>
  ${code == null ? '' : '<p class="code">$code</p>'
                '<button data-done="${texts.copied}">${texts.copy}</button>'}
  <p>$text</p>
</main>
${code == null ? '' : '<script>$_copyScript</script>'}
</html>
''',
      headers: {
        'content-type': 'text/html; charset=utf-8',
        'cache-control': 'no-store',
        'referrer-policy': 'no-referrer',
        'x-frame-options': 'DENY',
        'content-security-policy':
            "default-src 'none'; style-src 'unsafe-inline'; "
            "script-src 'sha256-$_copyHash'; "
            "frame-ancestors 'none'",
      },
    );
