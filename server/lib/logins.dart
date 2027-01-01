import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';

import 'db.dart';
import 'http.dart';
import 'login_texts.dart';

/// Кем человек оказался: номер, аккаунт Telegram или Google.
typedef Identity = ({
  String provider,
  String subject,
  String display,
  String name,
});

final _random = Random.secure();

/// Случайная строка для ссылок и ключей. Угадать нельзя.
String randomToken([int bytes = 32]) => base64Url
    .encode([for (var i = 0; i < bytes; i++) _random.nextInt(256)])
    .replaceAll('=', '');

/// Попытки входа. Любой способ заканчивается кодом, который вводят
/// в приложении. В базе только отпечаток кода.
class Logins {
  const Logins(this.db);

  final Pool<void> db;

  static const codeLength = 4;
  static const resendSeconds = 60;
  static const _maxAttempts = 5;

  /// На один номер в сутки. Иначе код из четырёх цифр можно подобрать,
  /// запрашивая новый каждую минуту.
  static const _maxCodesPerDay = 10;
  static const _maxAttemptsPerDay = 20;

  /// Код для входа, с нулями впереди.
  static String _newCode() => '${_random.nextInt(pow(10, codeLength).toInt())}'
      .padLeft(codeLength, '0');

  /// След кода: сам код в базе не лежит.
  static String _hash(String id, String code) =>
      sha256.convert(utf8.encode('$id:$code')).toString();

  /// Код на номер. [dailyLimit] выключают только в тестовом режиме.
  Future<({String id, String code})> startPhone(
    String phone, {
    required bool dailyLimit,
  }) => db.runTx((tx) async {
    // Два запроса сразу не должны дать два кода.
    await _lock(tx, 'phone:$phone');
    await tx.rows(
      "DELETE FROM logins WHERE created_at < now() - interval '2 days'",
    );
    final last = await tx.row(
      '''
      SELECT count(*)::int AS codes, coalesce(sum(attempts), 0)::int AS attempts,
        extract(epoch FROM now() - max(created_at))::int AS age
      FROM logins WHERE provider = 'phone' AND subject = @phone
        AND created_at > now() - interval '1 day'
      ''',
      {'phone': phone},
    );
    final wait = resendSeconds - (last!['age'] as int? ?? resendSeconds);
    if (wait > 0) throw ApiError(429, 'tooSoon', {'wait': wait});
    if (dailyLimit &&
        ((last['codes'] as int) >= _maxCodesPerDay ||
            (last['attempts'] as int) >= _maxAttemptsPerDay)) {
      throw const ApiError(429, 'tooMany');
    }
    final row = await tx.row(
      '''
      INSERT INTO logins (provider, subject, display, expires_at)
      VALUES ('phone', @phone, @phone, now()) RETURNING id::text AS id
      ''',
      {'phone': phone},
    );
    final id = row!['id'] as String;
    return (id: id, code: await _setCode(tx, id));
  });

  /// СМС не ушло: попытка не считается, можно сразу просить ещё раз.
  Future<void> forget(String id) =>
      db.rows('DELETE FROM logins WHERE id = @id::uuid', {'id': id});

  /// Вход, который подтвердят в Telegram или Google по строке state.
  ///
  /// [texts]: на каком языке ответить. Он едет в самой строке state, поэтому
  /// известен, даже когда ссылка устарела.
  Future<({String id, String state, String verifier})> startExternal(
    String provider, {
    LoginTexts texts = LoginTexts.ru,
  }) async {
    final state = '${randomToken(24)}${texts.name}';
    final verifier = randomToken();
    final row = await db.row(
      '''
      INSERT INTO logins (provider, state, verifier, expires_at)
      VALUES (@provider, @state, @verifier, now() + interval '10 minutes')
      RETURNING id::text AS id
      ''',
      {'provider': provider, 'state': state, 'verifier': verifier},
    );
    return (id: row!['id'] as String, state: state, verifier: verifier);
  }

  /// Язык из строки state, см. [startExternal].
  static LoginTexts textsOf(String state) =>
      LoginTexts.of(state.length > 32 ? state.substring(32) : null);

  /// Ссылка Google срабатывает один раз. null, если она чужая, старая
  /// или уже использована.
  Future<({String id, String verifier})?> takeGoogle(String state) async {
    final row = await db.row(
      '''
      UPDATE logins SET state = NULL
      WHERE state = @state AND provider = 'google' AND expires_at > now()
      RETURNING id::text AS id, verifier
      ''',
      {'state': state},
    );
    return row == null
        ? null
        : (id: row['id'] as String, verifier: row['verifier'] as String);
  }

  /// Google сказал, кто это. Возвращает код для приложения.
  Future<String> confirmGoogle(String id, Identity who) => db.runTx((tx) async {
    await _setIdentity(tx, id, who);
    return _setCode(tx, id);
  });

  /// Боту прислали state. null, если ссылка старая или её уже открыл другой.
  /// Тот же человек может нажать ещё раз и получить новый код.
  Future<String?> confirmTelegram(String state, Identity who) =>
      db.runTx((tx) async {
        final row = await tx.row(
          '''
          SELECT id::text AS id FROM logins
          WHERE state = @state AND provider = 'telegram' AND used_at IS NULL
            AND expires_at > now() AND attempts < $_maxAttempts
            AND (subject IS NULL OR subject = @subject)
          FOR UPDATE
          ''',
          {'state': state, 'subject': who.subject},
        );
        if (row == null) return null;
        final id = row['id'] as String;
        await _setIdentity(tx, id, who);
        return _setCode(tx, id);
      });

  /// Проверяет код. Верный срабатывает один раз.
  Future<Identity> check(String id, String code) async {
    // Попытку записываем до сравнения: иначе запросами сразу можно
    // перебрать больше кодов, чем разрешено.
    final row = await db.row(
      '''
      UPDATE logins SET attempts = attempts + 1
      WHERE id = @id::uuid AND used_at IS NULL AND code_hash IS NOT NULL
        AND expires_at > now() AND attempts < $_maxAttempts
      RETURNING provider, subject, display, name, code_hash, attempts
      ''',
      {'id': id},
    );
    if (row == null) {
      // Код ещё не выдан: в Telegram или Google не дошли до конца.
      final waiting = await db.row(
        'SELECT 1 AS yes FROM logins WHERE id = @id::uuid '
        'AND code_hash IS NULL AND expires_at > now()',
        {'id': id},
      );
      throw ApiError(400, waiting == null ? 'codeExpired' : 'wrongCode');
    }
    if (row['code_hash'] != _hash(id, code)) {
      final last = row['attempts'] as int >= _maxAttempts;
      throw ApiError(400, last ? 'codeExpired' : 'wrongCode');
    }
    final used = await db.row(
      'UPDATE logins SET used_at = now() '
      'WHERE id = @id::uuid AND used_at IS NULL RETURNING 1 AS yes',
      {'id': id},
    );
    if (used == null) throw const ApiError(400, 'codeExpired');
    return (
      provider: row['provider'] as String,
      subject: row['subject'] as String,
      display: row['display'] as String,
      name: row['name'] as String,
    );
  }

  /// Находит человека или заводит нового и открывает сессию.
  /// [role]: что он выбрал на экране «Кто вы?».
  Future<({String token, int user})> signIn(Identity who, String? role) =>
      db.runTx((tx) async {
        await _lock(tx, '${who.provider}:${who.subject}');
        var user = await _owner(tx, who);
        if (user == null) {
          final row = await tx.row(
            'INSERT INTO users (name) VALUES (@name) RETURNING id',
            {'name': who.name},
          );
          user = row!['id'] as int;
          await _addIdentity(tx, user, who);
        } else {
          // Почта или @имя могли поменяться.
          await tx.rows(
            'UPDATE identities SET display = @display '
            'WHERE provider = @provider AND subject = @subject',
            {
              'display': who.display,
              'provider': who.provider,
              'subject': who.subject,
            },
          );
        }
        if (role != null) {
          await tx.rows('UPDATE users SET role = @role WHERE id = @id', {
            'role': role,
            'id': user,
          });
        }
        final token = randomToken();
        await tx.rows(
          'INSERT INTO sessions (token_hash, user_id) VALUES (@hash, @user)',
          {'hash': hashToken(token), 'user': user},
        );
        return (token: token, user: user);
      });

  /// Ещё один способ входа для того же человека.
  Future<void> link(int user, Identity who) => db.runTx((tx) async {
    await _lock(tx, '${who.provider}:${who.subject}');
    await _lock(tx, 'user:$user');
    final owner = await _owner(tx, who);
    if (owner == user) return;
    if (owner != null) throw const ApiError(409, 'identityTaken');
    final has = await tx.row(
      'SELECT 1 AS yes FROM identities '
      'WHERE user_id = @user AND provider = @provider',
      {'user': user, 'provider': who.provider},
    );
    if (has != null) throw const ApiError(409, 'alreadyLinked');
    await _addIdentity(tx, user, who);
  });

  /// Замок по имени до конца транзакции: два входа сразу идут по очереди.
  static Future<void> _lock(Session tx, String key) => tx.rows(
    'SELECT pg_advisory_xact_lock(hashtextextended(@key, 0))::text',
    {'key': key},
  );

  /// Чей это номер или аккаунт. null: ещё ничей.
  static Future<int?> _owner(Session tx, Identity who) async =>
      (await tx.row(
            'SELECT user_id FROM identities '
            'WHERE provider = @provider AND subject = @subject',
            {'provider': who.provider, 'subject': who.subject},
          ))?['user_id']
          as int?;

  /// Привязывает способ входа к человеку.
  static Future<void> _addIdentity(Session tx, int user, Identity who) =>
      tx.rows(
        'INSERT INTO identities (provider, subject, user_id, display) '
        'VALUES (@provider, @subject, @user, @display)',
        {
          'provider': who.provider,
          'subject': who.subject,
          'user': user,
          'display': who.display,
        },
      );

  /// Запоминает, кто именно входит в этой попытке.
  static Future<void> _setIdentity(Session tx, String id, Identity who) =>
      tx.rows(
        'UPDATE logins SET subject = @subject, display = @display, '
        'name = @name WHERE id = @id::uuid',
        {
          'subject': who.subject,
          'display': who.display,
          'name': who.name,
          'id': id,
        },
      );

  /// Ставит попытке новый код и возвращает его.
  static Future<String> _setCode(Session tx, String id) async {
    final code = _newCode();
    await tx.rows(
      "UPDATE logins SET code_hash = @hash, expires_at = now() + interval "
      "'5 minutes' WHERE id = @id::uuid",
      {'hash': _hash(id, code), 'id': id},
    );
    return code;
  }
}
