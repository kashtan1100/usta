import 'dart:convert';
import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/payments.dart';
import 'package:usta_server/postgres_process.dart';
import 'package:usta_server/staff.dart';

/// Чистая база `usta_test`. Рабочую базу `usta` тесты не трогают.
/// Каждый файл тестов вызывает это в setUpAll.
///
/// Чтобы запустить несколько файлов сразу, каждому нужна своя база:
/// переменная окружения `TEST_DB`, имя начинается с `usta_test`.
Future<Pool<void>> openTestDatabase() async {
  final config = Config.load();
  await PostgresProcess(config).start();
  final name = Platform.environment['TEST_DB'] ?? 'usta_test';
  // Схему ниже стираем целиком: рабочая база сюда попасть не должна.
  if (!name.startsWith('usta_test')) throw ArgumentError.value(name);
  await ensureDatabase(config, name);
  final db = openDatabase(config, name: name);
  await db.execute('DROP SCHEMA public CASCADE');
  await db.execute('CREATE SCHEMA public');
  await migrate(db);
  // Часы в тестах свои: отказы считаем с любого времени.
  await db.execute(
    "UPDATE settings SET value = 0 WHERE key = 'reliability_from'",
  );
  return db;
}

Future<int> addUser(Session db, {String role = 'client'}) async =>
    (await db.row(
          'INSERT INTO users (role, name) VALUES (@role, @name) '
          'RETURNING id',
          {'role': role, 'name': 'Тест'},
        ))!['id']
        as int;

Future<int> addMaster(Session db) async {
  final id = await addUser(db, role: 'master');
  await db.rows(
    'INSERT INTO masters (id, full_name, experience, districts, price_from) '
    "VALUES (@id, 'Мастер', 'from1to3', 'Чиланзар', 100000)",
    {'id': id},
  );
  return id;
}

/// Запись в окно [hour]–[hour]+3 в день [day] от 1 января 2030.
Future<int> addBooking(
  Session db, {
  required int client,
  required int master,
  int day = 0,
  int hour = 9,
  String status = 'pending',
}) async =>
    (await db.row(
          '''
          INSERT INTO bookings (client_id, master_id, task, address, starts_at,
            ends_at, status, respond_by, arrival_code)
          SELECT @client, @master, 'Кран', 'Адрес', t, t + interval '3 hours',
            @status, t - interval '1 day', '1234'
          FROM (SELECT timestamptz '2030-01-01 00:00+05'
            + make_interval(days => @day, hours => @hour) AS t) x
          RETURNING id
          ''',
          {
            'client': client,
            'master': master,
            'day': day,
            'hour': hour,
            'status': status,
          },
        ))!['id']
        as int;

/// Приложение для тестов: шлёт запросы прямо в [handler], без сети.
class TestClient {
  TestClient(this.handler);

  final Handler handler;
  String? token;

  Future<(int, Map<String, dynamic>)> send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final response = await handler(
      Request(
        method,
        Uri.parse('http://localhost:8090$path'),
        headers: {if (token != null) 'authorization': 'Bearer $token'},
        body: body == null ? null : jsonEncode(body),
      ),
    );
    return (
      response.statusCode,
      jsonDecode(await response.readAsString()) as Map<String, dynamic>,
    );
  }

  /// Запрос, который должен пройти.
  Future<Map<String, dynamic>> ok(
    String method,
    String path, [
    Object? body,
  ]) async {
    final (status, json) = await send(method, path, body);
    if (status != 200) throw StateError('$method $path: $status $json');
    return json;
  }

  /// Запрос, который должен получить отказ. Возвращает его код.
  Future<String> fail(String method, String path, [Object? body]) async {
    final (status, json) = await send(method, path, body);
    if (status == 200) throw StateError('$method $path прошёл: $json');
    return json['error'] as String;
  }

  /// Вход по номеру в тестовом режиме.
  Future<Map<String, dynamic>> signIn(String phone, {String? role}) async {
    final login = await ok('POST', '/auth/start', {
      'provider': 'phone',
      'phone': phone,
    });
    final result = await ok('POST', '/auth/verify', {
      'loginId': login['loginId'],
      'code': login['devCode'],
      'role': ?role,
    });
    token = result['token'] as String;
    return result['me'] as Map<String, dynamic>;
  }
}

/// Провайдер, который помнит, что списал, и умеет ломаться.
class Bank implements PaymentProvider {
  final charged = <String, int>{};
  final refunded = <String, int>{};
  int calls = 0;
  ChargeResult answer = ChargeResult.paid;

  /// Деньги списались, а ответ до нас не дошёл.
  bool loseAnswer = false;
  bool refundsBroken = false;

  @override
  String get name => 'bank';

  @override
  Future<ChargeResult> charge(Charge charge) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (answer == ChargeResult.paid) charged[charge.key] = charge.amount;
    if (loseAnswer) throw StateError('ответ потерялся');
    return answer;
  }

  @override
  Future<void> refund(Charge charge, Refund refund) async {
    if (refundsBroken) throw StateError('возврат не прошёл');
    if (!charged.containsKey(charge.key)) throw StateError('не списывали');
    refunded[refund.key] = refund.amount;
  }

  /// Сколько денег сейчас снято с клиентов.
  int get balance =>
      charged.values.fold(0, (sum, amount) => sum + amount) -
      refunded.values.fold(0, (sum, amount) => sum + amount);
}

/// Делает человека сотрудником, как команда `bin/staff.dart`.
Future<void> addStaff(Session db, int user, StaffRole role) => db.rows(
  'INSERT INTO staff (user_id, role, name, created_at) '
  "VALUES (@id, @role, 'Сотрудник', now())",
  {'id': user, 'role': role.name},
);

/// Блокирует человека. Без [until] бессрочно.
Future<void> addBlock(
  Session db,
  int user, {
  required DateTime from,
  DateTime? until,
  String reason = 'Грубость',
}) => db.rows(
  'INSERT INTO user_blocks (user_id, starts_at, ends_at, reason, note) '
  "VALUES (@id, @from::timestamptz, @until::timestamptz, @reason, 'заметка')",
  {'id': user, 'from': from, 'until': until, 'reason': reason},
);
