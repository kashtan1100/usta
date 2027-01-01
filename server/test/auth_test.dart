import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/google.dart';
import 'package:usta_server/logins.dart';
import 'package:usta_server/server.dart';
import 'package:usta_server/telegram.dart';

import 'helpers.dart';

Config config({bool dev = true}) => Config.load(
  overrides: {
    'DEV': '$dev',
    'PORT': '8090',
    'TELEGRAM_BOT_TOKEN': '',
    'GOOGLE_CLIENT_ID': 'usta-client',
    'GOOGLE_CLIENT_SECRET': 'usta-secret',
  },
);

/// Любой код, кроме верного.
String wrong(String code) => code == '0000' ? '1111' : '0000';

void main() {
  late Pool<void> db;
  late TestClient app;

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    app = TestClient(createHandler(db, config()));
  });

  Future<Map<String, dynamic>> start(TestClient app, [String? phone]) => app.ok(
    'POST',
    '/auth/start',
    {'provider': 'phone', 'phone': phone ?? '901234567'},
  );
  Map<String, Object?> code(Map<String, dynamic> login, [String? value]) => {
    'loginId': login['loginId'],
    'code': value ?? login['devCode'],
  };
  Future<void> minuteLater() => db.execute(
    "UPDATE logins SET created_at = created_at - interval '61 seconds'",
  );

  group('телефон', () {
    test('новый человек, потом тот же самый', () async {
      final me = await app.signIn('901234567', role: 'master');
      expect(me['role'], 'master');
      expect(me['master'], isNull);
      expect(me['identities'], [
        {'provider': 'phone', 'display': '901234567'},
      ]);

      await minuteLater();
      final again = await TestClient(app.handler).signIn('901234567');
      expect(again['id'], me['id']);
      expect(again['role'], 'master', reason: 'роль не выбирали, она прежняя');
    });

    test('в базе только отпечатки', () async {
      final login = await start(app);
      final row = (await db.row('SELECT code_hash FROM logins'))!;
      expect(row['code_hash'], hasLength(64));
      expect(row.values, isNot(contains(login['devCode'])));

      await minuteLater();
      await app.signIn('901234567');
      final session = (await db.row('SELECT token_hash FROM sessions'))!;
      expect(session['token_hash'], isNot(app.token));
    });

    test('код срабатывает один раз', () async {
      final login = await start(app);
      await app.ok('POST', '/auth/verify', code(login));
      expect(
        await app.fail('POST', '/auth/verify', code(login)),
        'codeExpired',
      );
    });

    test('код живёт пять минут', () async {
      final login = await start(app);
      await db.execute(
        "UPDATE logins SET expires_at = expires_at - interval '5 minutes'",
      );
      expect(
        await app.fail('POST', '/auth/verify', code(login)),
        'codeExpired',
      );
    });

    test('после пяти ошибок не подходит и верный код', () async {
      final login = await start(app);
      final bad = code(login, wrong(login['devCode'] as String));
      for (var i = 0; i < 4; i++) {
        expect(await app.fail('POST', '/auth/verify', bad), 'wrongCode');
      }
      expect(await app.fail('POST', '/auth/verify', bad), 'codeExpired');
      expect(
        await app.fail('POST', '/auth/verify', code(login)),
        'codeExpired',
      );
    });

    test('запросами сразу больше пяти попыток не получить', () async {
      final login = await start(app);
      final bad = code(login, wrong(login['devCode'] as String));
      await Future.wait([
        for (var i = 0; i < 20; i++) app.send('POST', '/auth/verify', bad),
      ]);
      final row = await db.row('SELECT attempts FROM logins');
      expect(row!['attempts'], 5);
    });

    test('верный код два раза сразу: вход один', () async {
      final login = await start(app);
      final results = await Future.wait([
        for (var i = 0; i < 5; i++)
          app.send('POST', '/auth/verify', code(login)),
      ]);
      expect(results.where((result) => result.$1 == 200), hasLength(1));
    });

    test('новый код не чаще раза в минуту на номер', () async {
      final results = await Future.wait([
        for (var i = 0; i < 5; i++)
          app.send('POST', '/auth/start', {
            'provider': 'phone',
            'phone': '901234567',
          }),
      ]);
      expect(results.where((result) => result.$1 == 200), hasLength(1));
      final (status, json) = results.firstWhere((result) => result.$1 != 200);
      expect(status, 429);
      expect(json['error'], 'tooSoon');
      expect(json['wait'], inInclusiveRange(58, 60));

      await start(app, '901234568');
      await minuteLater();
      await start(app);
    });

    test('неправильные запросы', () async {
      for (final body in [
        {'provider': 'phone', 'phone': '12345'},
        {'provider': 'phone'},
        {'provider': 'vk'},
        <String, Object>{},
      ]) {
        expect(await app.fail('POST', '/auth/start', body), 'badRequest');
      }
      expect(
        await app.fail('POST', '/auth/verify', {'loginId': '1', 'code': '1'}),
        'badRequest',
      );
    });
  });

  group('настоящий режим', () {
    late List<String> sent;
    late TestClient live;

    setUp(() {
      sent = [];
      live = TestClient(
        createHandler(
          db,
          config(dev: false),
          sms: (phone, text) async => sent.add('$phone: $text'),
        ),
      );
    });

    test('код уходит только в СМС', () async {
      final login = await start(live);
      expect(login.keys, unorderedEquals(['loginId', 'wait']));
      final value = RegExp(r'\d{4}$').stringMatch(sent.single)!;
      await live.ok('POST', '/auth/verify', code(login, value));
    });

    test('без СМС-сервиса вход по телефону выключен', () async {
      final off = TestClient(createHandler(db, config(dev: false)));
      expect((await off.ok('GET', '/auth/methods'))['phone'], isFalse);
      expect(
        await off.fail('POST', '/auth/start', {
          'provider': 'phone',
          'phone': '901234567',
        }),
        'methodOff',
      );
    });

    test('СМС не ушло: можно сразу просить ещё раз', () async {
      final broken = TestClient(
        createHandler(
          db,
          config(dev: false),
          sms: (_, _) async => throw StateError('нет связи'),
        ),
      );
      expect(
        await broken.fail('POST', '/auth/start', {
          'provider': 'phone',
          'phone': '901234567',
        }),
        'server',
      );
      await start(live);
    });

    test('подобрать код за сутки не выйдет', () async {
      for (var i = 0; i < 10; i++) {
        await start(live);
        await minuteLater();
      }
      final body = {'provider': 'phone', 'phone': '901234567'};
      expect(await live.fail('POST', '/auth/start', body), 'tooMany');
      expect(sent, hasLength(10));
    });
  });

  group('Telegram', () {
    late List<Map<String, dynamic>> replies;
    late List<Map<String, dynamic>> updates;
    late List<int> offsets;
    late TelegramBot bot;
    late TestClient app;

    setUp(() async {
      replies = [];
      updates = [];
      offsets = [];
      bot = TelegramBot(
        'secret-token',
        Logins(db),
        retryDelay: Duration.zero,
        client: MockClient((request) async {
          expect(request.url.host, 'api.telegram.org');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final Object result;
          switch (request.url.pathSegments.last) {
            case 'getMe':
              result = {'username': 'usta_test_bot'};
            case 'getUpdates':
              offsets.add(body['offset'] as int);
              result = [...updates];
              if (updates.isEmpty) bot.stop();
              updates.clear();
            default:
              replies.add(body);
              result = {'message_id': 1};
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode({'ok': true, 'result': result})),
            200,
          );
        }),
      );
      app = TestClient(createHandler(db, config(), telegram: bot));
      await bot.run();
    });

    Map<String, dynamic> message(
      String text, {
      int from = 77,
      String chat = 'private',
      int id = 1,
    }) => {
      'update_id': id,
      'message': {
        'text': text,
        'chat': {'id': from, 'type': chat},
        'from': {
          'id': from,
          'first_name': 'Нигора',
          'last_name': 'Алиева',
          'username': 'nigora',
        },
      },
    };
    Future<Map<String, dynamic>> begin() =>
        app.ok('POST', '/auth/start', {'provider': 'telegram'});
    String state(Map<String, dynamic> login) =>
        Uri.parse(login['url'] as String).queryParameters['start']!;
    String codeFrom(Map<String, dynamic> reply) =>
        RegExp(r': (\d{4})').firstMatch(reply['text'] as String)!.group(1)!;

    test('бот присылает код, код открывает аккаунт', () async {
      expect((await app.ok('GET', '/auth/methods'))['telegram'], isTrue);
      final login = await begin();
      expect(login['url'], startsWith('https://t.me/usta_test_bot?start='));
      expect(login.keys, isNot(contains('devCode')));
      // Telegram принимает до 64 таких знаков.
      expect(state(login), matches(RegExp(r'^[A-Za-z0-9_-]{20,64}$')));
      // Бот ещё не ответил.
      expect(
        await app.fail('POST', '/auth/verify', code(login, '1234')),
        'wrongCode',
      );

      updates.add(message('/start ${state(login)}', id: 41));
      await bot.poll();
      expect(replies.single['chat_id'], 77);
      final result = await app.ok(
        'POST',
        '/auth/verify',
        code(login, codeFrom(replies.single)),
      );
      expect(result['me']['name'], 'Нигора Алиева');
      expect(result['me']['identities'], [
        {'provider': 'telegram', 'display': '@nigora'},
      ]);

      // Прочитанное второй раз не спрашиваем.
      updates.add(message('привет', id: 42));
      await bot.poll();
      expect(offsets.last, 42);
      expect(replies.last['text'], contains('откройте приложение'));
    });

    test('чужая ссылка: код получает открывший, а не приславший', () async {
      final login = await begin();
      updates.add(message('/start ${state(login)}'));
      await bot.poll();
      // Второй человек по той же ссылке кода не получит.
      updates.add(message('/start ${state(login)}', from: 88));
      await bot.poll();
      expect(replies.last['text'], contains('устарела'));
      // А тот же получит новый.
      updates.add(message('/start ${state(login)}'));
      await bot.poll();
      await app.ok('POST', '/auth/verify', code(login, codeFrom(replies.last)));
    });

    test('в группе бот молчит, на плохих сообщениях не застревает', () async {
      final login = await begin();
      updates
        ..add(message('/start ${state(login)}', chat: 'group'))
        ..add({'update_id': 2})
        ..add(message('/start нет такой', id: 3))
        ..add(message('/start abc', id: 4));
      await bot.poll();
      expect(replies, hasLength(2));
      expect(replies.last['text'], contains('устарела'));
    });

    test('код копируется одним нажатием, язык как в приложении', () async {
      final login = await app.ok('POST', '/auth/start', {
        'provider': 'telegram',
        'lang': 'uz_Cyrl',
      });
      expect(state(login), matches(RegExp(r'^[A-Za-z0-9_-]{20,64}$')));
      updates.add(message('/start ${state(login)}'));
      await bot.poll();
      expect(replies.single['text'], startsWith('Usta иловасига кириш коди'));
      final button =
          ((replies.single['reply_markup'] as Map)['inline_keyboard'] as List)
              .single[0];
      expect(button['copy_text'], {'text': codeFrom(replies.single)});
      // Ссылка устарела, а язык всё равно тот же.
      await db.execute(
        "UPDATE logins SET expires_at = now() - interval '1 second'",
      );
      updates.add(message('/start ${state(login)}'));
      await bot.poll();
      expect(replies.last['text'], contains('эскирган'));
      expect(replies.last, isNot(contains('reply_markup')));
    });

    test('ввели не то, устарело, вошли второй раз', () async {
      final login = await begin();
      updates.add(message('/start ${state(login)}'));
      await bot.poll();
      final value = codeFrom(replies.last);
      expect(
        await app.fail('POST', '/auth/verify', code(login, wrong(value))),
        'wrongCode',
      );
      final first = await app.ok('POST', '/auth/verify', code(login, value));
      // Код уже сработал: ссылка больше ничего не даёт.
      updates.add(message('/start ${state(login)}'));
      await bot.poll();
      expect(replies.last['text'], contains('устарела'));

      final again = await begin();
      updates.add(message('/start ${state(again)}'));
      await bot.poll();
      final second = await app.ok(
        'POST',
        '/auth/verify',
        code(again, codeFrom(replies.last)),
      );
      expect(second['me']['id'], first['me']['id']);
      // Вход на втором устройстве не выкидывает с первого.
      for (final result in [first, second]) {
        app.token = result['token'] as String;
        await app.ok('GET', '/me');
      }
    });

    test('без ключа способ выключен', () async {
      final off = TestClient(createHandler(db, config()));
      expect((await off.ok('GET', '/auth/methods'))['telegram'], isFalse);
      expect(
        await off.fail('POST', '/auth/start', {'provider': 'telegram'}),
        'methodOff',
      );
    });
  });

  group('Telegram отказал', () {
    /// Бот отвечает по списку: ответ, обрыв (null), в конце останавливается.
    Future<(List<String>, TelegramBot, int)> play(
      List<(int, Object)?> script,
    ) async {
      final log = <String>[];
      var asked = 0;
      late final TelegramBot bot;
      bot = TelegramBot(
        'secret-token',
        Logins(db),
        retryDelay: Duration.zero,
        log: log.add,
        client: MockClient((request) async {
          final step = script[asked++];
          if (asked == script.length) bot.stop();
          if (step == null) throw http.ClientException('${request.url}');
          final (status, body) = step;
          return http.Response(
            jsonEncode(
              status == 200
                  ? {'ok': true, 'result': body}
                  : {
                      'ok': false,
                      'error_code': status,
                      'description': body,
                      if (status == 429) 'parameters': {'retry_after': 1},
                    },
            ),
            status,
          );
        }),
      );
      await bot.run();
      expect(log.join(), isNot(contains('secret-token')));
      return (log, bot, asked);
    }

    const me = (200, {'username': 'usta_test_bot'});
    const none = (200, <Object>[]);
    const conflict = (409, 'Conflict: terminated by other getUpdates request');

    test('ключ неверный: понятно, один раз и без самого ключа', () async {
      final (log, bot, _) = await play([
        (401, 'Unauthorized'),
        (401, 'Unauthorized'),
        (404, 'Not Found'),
      ]);
      expect(log.single, contains('Проверьте TELEGRAM_BOT_TOKEN'));
      expect(bot.isReady, isFalse);
    });

    test('ключ отозвали на ходу: кнопка закрывается', () async {
      final (log, bot, _) = await play([
        me,
        none,
        (401, 'Unauthorized'),
        (401, 'Unauthorized'),
      ]);
      expect(log, hasLength(2));
      expect(log.first, contains('@usta_test_bot'));
      expect(bot.isReady, isFalse);
    });

    test('второй сервер и чужой webhook', () async {
      final (log, bot, _) = await play([me, conflict, conflict, none, none]);
      expect(log, [
        contains('вход работает'),
        contains('ещё один запущенный сервер'),
        contains('вход работает'),
      ]);
      expect(bot.isReady, isTrue);
      const webhook = (
        409,
        "Conflict: can't use getUpdates method while webhook is active",
      );
      final (other, _, _) = await play([me, webhook, webhook]);
      expect(other.last, contains('webhook'));
    });

    test('обрыв связи бот переживает', () async {
      final (log, bot, _) = await play([null, null, me, none, null, null]);
      expect(log.first, contains('нет связи'));
      expect(log.last, contains('нет связи'));
      expect(bot.isReady, isTrue);
    });

    test('код дойдёт, даже если ответ отправился не сразу', () async {
      final login = await Logins(db).startExternal('telegram');
      final (_, _, asked) = await play([
        me,
        (
          200,
          [
            {
              'update_id': 1,
              'message': {
                'text': '/start ${login.state}',
                'chat': {'id': 77, 'type': 'private'},
                'from': {'id': 77, 'first_name': 'Nigora'},
              },
            },
          ],
        ),
        null,
        (429, 'Too Many Requests'),
        (200, {'message_id': 1}),
        none,
      ]);
      expect(asked, 6);
    });
  });

  group('Google', () {
    late List<String> log;
    late GoogleLogin google;

    /// Что ответит Google. null: как обычно.
    http.Response Function()? answer;
    late Map<String, String> asked;
    late Map<String, Object?> claims;
    late TestClient app;

    setUp(() {
      asked = {};
      log = [];
      answer = null;
      claims = {
        'iss': 'https://accounts.google.com',
        'aud': 'usta-client',
        'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        'sub': '1122334455',
        'email': 'lola@example.com',
        'name': 'Лола',
      };
      final settings = config();
      app = TestClient(
        createHandler(
          db,
          settings,
          google: google = GoogleLogin(
            settings,
            Logins(db),
            log: log.add,
            client: MockClient((request) async {
              expect('${request.url}', 'https://oauth2.googleapis.com/token');
              asked = request.bodyFields;
              if (answer case final answer?) return answer();
              final payload = base64Url
                  .encode(utf8.encode(jsonEncode(claims)))
                  .replaceAll('=', '');
              return http.Response(
                jsonEncode({'id_token': 'h.$payload.s'}),
                200,
              );
            }),
          ),
        ),
      );
    });

    Future<String> page(String query) async {
      final response = await app.handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8090/auth/google/callback?$query'),
        ),
      );
      expect(response.headers['content-type'], contains('text/html'));
      return response.readAsString();
    }

    Future<(Map<String, dynamic>, Map<String, String>)> begin() async {
      final login = await app.ok('POST', '/auth/start', {'provider': 'google'});
      return (login, Uri.parse(login['url'] as String).queryParameters);
    }

    String? codeOn(String page) =>
        RegExp(r'class="code">(\d{4})<').firstMatch(page)?.group(1);

    test('страница показывает код, код открывает аккаунт', () async {
      final (login, query) = await begin();
      expect(
        query['redirect_uri'],
        'http://localhost:8090/auth/google/callback',
      );
      final shown = await page('state=${query['state']}&code=abc');
      expect(asked['code'], 'abc');
      expect(asked['client_secret'], 'usta-secret');
      // PKCE: Google получил тот секрет, отпечаток которого был в ссылке.
      expect(
        base64Url
            .encode(sha256.convert(ascii.encode(asked['code_verifier']!)).bytes)
            .replaceAll('=', ''),
        query['code_challenge'],
      );

      final result = await app.ok(
        'POST',
        '/auth/verify',
        code(login, codeOn(shown)),
      );
      expect(result['me']['name'], 'Лола');
      expect(result['me']['identities'], [
        {'provider': 'google', 'display': 'lola@example.com'},
      ]);
      // Ссылка возврата одноразовая.
      expect(
        await page('state=${query['state']}&code=abc'),
        contains('Ссылка устарела'),
      );
    });

    test('код копируется, страница на языке приложения', () async {
      final login = await app.ok('POST', '/auth/start', {
        'provider': 'google',
        'lang': 'en',
      });
      final state = Uri.parse(login['url'] as String).queryParameters['state'];
      final response = await app.handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8090/auth/google/callback?state=$state&code=a',
          ),
        ),
      );
      final body = await response.readAsString();
      expect(body, contains('<html lang="en">'));
      expect(body, contains('Copy the code'));
      // Браузер выполнит только наш скрипт, отпечаток должен совпасть.
      final script = RegExp('<script>(.*)</script>').firstMatch(body)![1]!;
      final hash = base64.encode(sha256.convert(utf8.encode(script)).bytes);
      expect(
        response.headers['content-security-policy'],
        contains("script-src 'sha256-$hash'"),
      );
      expect(await page('state=$state&code=a'), contains('link has expired'));
    });

    test('с телефона закрыт, с этого компьютера открыт', () async {
      Future<(int, Map<String, dynamic>)> ask(
        String host,
        String method,
        String path, [
        Object? body,
      ]) async {
        final response = await app.handler(
          Request(
            method,
            Uri.parse('http://$host:8090$path'),
            body: body == null ? null : jsonEncode(body),
          ),
        );
        return (
          response.statusCode,
          jsonDecode(await response.readAsString()) as Map<String, dynamic>,
        );
      }

      for (final host in ['192.168.1.5', '10.0.2.2']) {
        final (_, methods) = await ask(host, 'GET', '/auth/methods');
        expect(methods['google'], isFalse);
        expect(methods['onComputer'], ['google']);
        final (_, refused) = await ask(host, 'POST', '/auth/start', {
          'provider': 'google',
        });
        expect(refused['error'], 'methodOnComputer');
      }
      final (_, here) = await ask('127.0.0.1', 'GET', '/auth/methods');
      expect(here['google'], isTrue);
      expect(here, isNot(contains('onComputer')));
    });

    test('ключи проверяются при запуске', () async {
      http.Response error(String code, int status) =>
          http.Response(jsonEncode({'error': code}), status);
      answer = () => error('invalid_grant', 400);
      await google.check();
      expect(log, ['Google: вход работает']);
      expect(google.isReady, isTrue);

      // Сначала обрыв: подождёт и спросит снова.
      var tries = 0;
      answer = () => tries++ == 0
          ? throw http.ClientException('обрыв')
          : error('redirect_uri_mismatch', 400);
      await google.check(retryDelay: Duration.zero);
      expect(log.last, contains('http://localhost:8090/auth/google/callback'));
      expect(google.isReady, isTrue);

      answer = () => error('invalid_client', 401);
      await google.check();
      expect(log.last, contains('Проверьте GOOGLE_CLIENT_ID'));
      expect((await app.ok('GET', '/auth/methods'))['google'], isFalse);
      expect(log.join(), isNot(contains('usta-secret')));

      final half = Config.load(
        overrides: {'GOOGLE_CLIENT_ID': 'a', 'GOOGLE_CLIENT_SECRET': ''},
      );
      await GoogleLogin(half, Logins(db), log: log.add).check();
      expect(log.last, contains('не хватает GOOGLE_CLIENT_SECRET'));
    });

    test('обрыв и неверный ключ посреди входа', () async {
      var (login, query) = await begin();
      answer = () => throw http.ClientException('обрыв usta-secret');
      expect(
        await page('state=${query['state']}&code=abc'),
        contains('Не получилось войти'),
      );
      expect(
        await app.fail('POST', '/auth/verify', code(login, '1234')),
        'wrongCode',
      );
      answer = () => http.Response('{"error":"invalid_client"}', 401);
      (_, query) = await begin();
      await page('state=${query['state']}&code=abc');
      expect(log.last, contains('ключи не подошли'));
      expect(log.join(), isNot(contains('usta-secret')));
      expect(google.isReady, isFalse);
    });

    test('чужой state, отказ и ответ для другого приложения', () async {
      expect(await page('state=abc&code=abc'), contains('Ссылка устарела'));
      expect(await page('code=abc'), contains('Ссылка устарела'));
      expect(asked, isEmpty);

      var (_, query) = await begin();
      expect(
        await page('state=${query['state']}&error=access_denied'),
        contains('Вход отменён'),
      );

      for (final change in [
        {'aud': 'other-client'},
        {'iss': 'https://evil.example'},
        {'exp': 1000},
      ]) {
        final saved = claims;
        claims = {...claims, ...change};
        (_, query) = await begin();
        final shown = await page('state=${query['state']}&code=abc');
        expect(shown, contains('Не получилось войти'));
        expect(codeOn(shown), isNull);
        claims = saved;
      }
    });
  });

  group('привязка', () {
    // Сессии общие для всех способов: срока у них нет.
    test('вход держится, пока не вышли сами', () async {
      await app.signIn('901234567');
      final phone = app.token;
      await minuteLater();
      await app.signIn('901234567');
      final tablet = app.token;
      await db.execute(
        "UPDATE sessions SET created_at = created_at - interval '3 years', "
        "seen_at = seen_at - interval '3 years'",
      );
      // Сервер перезапустили: таблицы проверяются заново.
      expect(await migrate(db), isEmpty);
      final restarted = TestClient(createHandler(db, config()));
      for (final token in [phone, tablet]) {
        restarted.token = token;
        await restarted.ok('GET', '/me');
      }
      // Вышли на планшете: телефон остаётся.
      await restarted.ok('POST', '/auth/signout');
      final (status, body) = await restarted.send('GET', '/me');
      expect(status, 401);
      expect(body, {'error': 'unauthorized', 'session': 'none'});
      restarted.token = phone;
      await restarted.ok('GET', '/me');
    });

    test('второй способ ведёт в тот же аккаунт', () async {
      final me = await app.signIn('901234567');
      final logins = Logins(db);
      const who = (
        provider: 'google',
        subject: '1',
        display: 'a@example.com',
        name: 'А',
      );
      Future<Map<String, Object?>> google(Identity who) async {
        final login = await logins.startExternal('google');
        final code = await logins.confirmGoogle(login.id, who);
        return {'loginId': login.id, 'code': code};
      }

      final linked = await app.ok('POST', '/auth/link', await google(who));
      expect(linked['id'], me['id']);
      expect(linked['identities'], hasLength(2));

      final other = TestClient(app.handler);
      final result = await other.ok('POST', '/auth/verify', await google(who));
      expect(result['me']['id'], me['id']);

      // Занятый способ не отобрать, второй такой же не добавить.
      final stranger = TestClient(app.handler);
      await stranger.signIn('901234568');
      expect(
        await stranger.fail('POST', '/auth/link', await google(who)),
        'identityTaken',
      );
      expect(
        await app.fail(
          'POST',
          '/auth/link',
          await google((
            provider: 'google',
            subject: '2',
            display: 'b@example.com',
            name: 'Б',
          )),
        ),
        'alreadyLinked',
      );
      app.token = null;
      expect(
        await app.fail('POST', '/auth/link', await google(who)),
        'unauthorized',
      );
    });
  });
}
