import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'logins.dart';

/// Бот для входа. Сам спрашивает у Telegram новые сообщения, поэтому серверу
/// не нужен адрес в интернете.
class TelegramBot {
  TelegramBot(
    this._token,
    this._logins, {
    http.Client? client,
    this.retryDelay = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  final String _token;
  final Logins _logins;
  final http.Client _client;
  final Duration retryDelay;

  String? _username;
  int _offset = 0;
  bool _stopped = false;

  /// Telegram ответил, ключ верный.
  bool get isReady => _username != null;

  /// Ссылка, которую открывает приложение.
  String link(String state) => 'https://t.me/$_username?start=$state';

  /// Работает, пока не вызвали [stop]. Обрывы связи переживает.
  Future<void> run() async {
    while (!_stopped) {
      try {
        _username ??= (await _call('getMe', {}))['username'] as String;
        await poll();
      } catch (error) {
        if (_stopped) return;
        // В адресе запроса лежит ключ бота, поэтому саму ошибку не печатаем.
        stderr.writeln(
          'Telegram: ${error is _TelegramError ? error.text : 'нет связи'}',
        );
        await Future<void>.delayed(retryDelay);
      }
    }
  }

  /// Перестаёт слушать бота.
  void stop() {
    _stopped = true;
    _client.close();
  }

  /// Один запрос новых сообщений. Если их нет, Telegram держит его 25 секунд.
  Future<void> poll() async {
    final updates = await _call('getUpdates', {
      'offset': _offset,
      'timeout': 25,
      'allowed_updates': ['message'],
    });
    for (final update in updates as List) {
      // Сначала отмечаем прочитанным: на плохом сообщении бот не застрянет.
      _offset = (update['update_id'] as int) + 1;
      try {
        await _answer(update['message'] as Map<String, dynamic>);
      } on _TelegramError catch (error) {
        stderr.writeln('Telegram: ${error.text}');
      } catch (error) {
        stderr.writeln('Telegram: сообщение пропущено, ${error.runtimeType}');
      }
    }
  }

  /// Отвечает человеку, который написал боту.
  Future<void> _answer(Map<String, dynamic> message) async {
    final chat = message['chat'] as Map<String, dynamic>;
    // В группе код увидели бы все.
    if (chat['type'] != 'private') return;
    final text = message['text'];
    if (text is! String) return;
    final [command, ...rest] = text.trim().split(RegExp(r'\s+'));

    final String reply;
    if (command != '/start' || rest.length != 1) {
      reply = 'Чтобы войти, откройте приложение Usta и нажмите «Telegram».';
    } else {
      final from = message['from'] as Map<String, dynamic>;
      final name = [
        from['first_name'],
        from['last_name'],
      ].whereType<String>().join(' ').trim();
      final username = from['username'] as String?;
      final code = await _logins.confirmTelegram(rest.single, (
        provider: 'telegram',
        subject: '${from['id']}',
        display: username == null ? name : '@$username',
        name: name,
      ));
      reply = code == null
          ? 'Ссылка для входа устарела. Нажмите «Telegram» в приложении '
                'ещё раз.'
          : 'Код для входа в Usta: $code\n\n'
                'Введите его в приложении, он действует 5 минут. '
                'Никому не сообщайте код. Если вы не входили в Usta, '
                'ничего не делайте.';
    }
    await _call('sendMessage', {'chat_id': chat['id'], 'text': reply});
  }

  /// Запрос к Telegram.
  Future<dynamic> _call(String method, Map<String, Object?> body) async {
    final response = await _client
        .post(
          Uri.https('api.telegram.org', '/bot$_token/$method'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 40));
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json['ok'] != true) {
      throw _TelegramError('${json['description'] ?? response.statusCode}');
    }
    return json['result'];
  }
}

/// Telegram отказал. Текст только для журнала сервера.
class _TelegramError implements Exception {
  const _TelegramError(this.text);

  final String text;
}
