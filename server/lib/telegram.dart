import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'login_texts.dart';
import 'logins.dart';

/// Бот для входа. Сам спрашивает у Telegram новые сообщения, поэтому серверу
/// не нужен адрес в интернете.
class TelegramBot {
  TelegramBot(
    this._token,
    this._logins, {
    http.Client? client,
    this.retryDelay = const Duration(seconds: 10),
    void Function(String line)? log,
  }) : _client = client ?? http.Client(),
       _log = log ?? stderr.writeln;

  final String _token;
  final Logins _logins;
  final http.Client _client;
  final Duration retryDelay;
  final void Function(String line) _log;

  /// Что уже написано в окне: одна и та же беда не повторяется каждые 10 секунд.
  String? _said;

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
        if (_said == null) _say('вход работает, бот @$_username');
        await poll();
        _say('вход работает, бот @$_username');
      } catch (error) {
        if (_stopped) return;
        // В адресе запроса лежит ключ бота, поэтому саму ошибку не печатаем.
        final refusal = error is _TelegramError ? error : null;
        // Ключ отозвали: кнопка входа закроется.
        if (refusal?.isBadKey ?? false) _username = null;
        _say(refusal?.advice ?? 'нет связи, пробую снова');
        await Future<void>.delayed(refusal?.retryAfter ?? retryDelay);
      }
    }
  }

  void _say(String text) {
    if (text == _said) return;
    _said = text;
    _log('Telegram: $text');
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
        _log('Telegram: ${error.advice}');
      } catch (error) {
        _log('Telegram: сообщение пропущено, ${error.runtimeType}');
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

    final from = message['from'] as Map<String, dynamic>;

    final String reply;
    String? code;
    var texts = LoginTexts.of(from['language_code']);
    if (command != '/start' || rest.length != 1) {
      reply = texts.hello;
    } else {
      texts = Logins.textsOf(rest.single);
      final name = [
        from['first_name'],
        from['last_name'],
      ].whereType<String>().join(' ').trim();
      final username = from['username'] as String?;
      code = await _logins.confirmTelegram(rest.single, (
        provider: 'telegram',
        subject: '${from['id']}',
        display: username == null ? name : '@$username',
        name: name,
      ));
      reply = code == null
          ? '${texts.oldTitle}. ${texts.again}'
          : '${texts.codeTitle}: $code\n\n${texts.enter} ${texts.secret}';
    }
    await _send({
      'chat_id': chat['id'],
      'text': reply,
      if (code != null)
        'reply_markup': {
          'inline_keyboard': [
            [
              {
                'text': texts.copy,
                'copy_text': {'text': code},
              },
            ],
          ],
        },
    });
  }

  /// Ответ с кодом человек ждёт, поэтому обрыв связи его не отменяет.
  Future<void> _send(Map<String, Object?> body) async {
    for (var left = 2; ; left--) {
      try {
        await _call('sendMessage', body);
        return;
      } catch (error) {
        final refusal = error is _TelegramError ? error : null;
        final canRetry = refusal == null || refusal.retryAfter != null;
        if (_stopped || left == 0 || !canRetry) rethrow;
        await Future<void>.delayed(refusal?.retryAfter ?? retryDelay ~/ 5);
      }
    }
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
      throw _TelegramError(
        json['error_code'] as int? ?? response.statusCode,
        '${json['description'] ?? response.statusCode}',
        switch (json['parameters']) {
          {'retry_after': final int seconds} => Duration(seconds: seconds),
          _ => null,
        },
      );
    }
    return json['result'];
  }
}

/// Telegram отказал. Текст только для журнала сервера.
class _TelegramError implements Exception {
  const _TelegramError(this.code, this.text, this.retryAfter);

  final int code;
  final String text;

  /// Слишком часто: сколько подождать.
  final Duration? retryAfter;

  /// Так Telegram отвечает и на отозванный ключ, и на вписанный с опиской.
  bool get isBadKey => code == 401 || code == 404;

  /// Что случилось и что сделать.
  String get advice => switch (code) {
    401 || 404 =>
      'ключ бота не подошёл. Проверьте TELEGRAM_BOT_TOKEN в server/.env '
          'и запустите сервер снова',
    409 when text.contains('webhook') =>
      'к боту подключён другой сайт (webhook), сообщения сюда не приходят. '
          'Создайте для Usta отдельного бота',
    409 =>
      'этого бота слушает ещё один запущенный сервер. Закройте лишнее окно '
          'сервера, иначе код может не прийти',
    429 => 'слишком много запросов, жду',
    _ => text,
  };
}
