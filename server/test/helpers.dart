import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/postgres_process.dart';

/// Чистая база `usta_test`. Рабочую базу `usta` тесты не трогают.
/// Каждый файл тестов вызывает это в setUpAll.
Future<Pool<void>> openTestDatabase() async {
  final config = Config.load();
  await PostgresProcess(config).start();
  await ensureDatabase(config, 'usta_test');
  final db = openDatabase(config, name: 'usta_test');
  await db.execute('DROP SCHEMA public CASCADE');
  await db.execute('CREATE SCHEMA public');
  await migrate(db);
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
