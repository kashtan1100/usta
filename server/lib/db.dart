import 'dart:io';

import 'package:postgres/postgres.dart';

import 'config.dart';

export 'package:postgres/postgres.dart' show Session, TxSession;

typedef Row = Map<String, dynamic>;

/// Запросы одной строкой. Значения передавать только через `@имя`,
/// в текст запроса не вклеивать.
extension Query on Session {
  /// Все строки ответа. Значения только через [values], не внутри [sql].
  Future<List<Row>> rows(String sql, [Map<String, Object?>? values]) async {
    final result = await execute(Sql.named(sql), parameters: values);
    return [for (final row in result) row.toColumnMap()];
  }

  /// Первая строка ответа или null.
  Future<Row?> row(String sql, [Map<String, Object?>? values]) async =>
      (await rows(sql, values)).firstOrNull;
}

/// Список строк для колонки `text[]`.
TypedValue<Object> textArray(Iterable<String> values) =>
    TypedValue(Type.textArray, values.toList());

/// Открывает соединения с базой.
Pool<void> openDatabase(Config config, {String? name}) => Pool.withEndpoints(
  [
    Endpoint(
      host: '127.0.0.1',
      port: config.dbPort,
      database: name ?? config.dbName,
      username: config.dbUser,
      password: config.dbPassword,
    ),
  ],
  settings: const PoolSettings(
    maxConnectionCount: 10,
    sslMode: SslMode.disable,
  ),
);

/// Создаёт базу [name], если её нет.
Future<void> ensureDatabase(Config config, String name) async {
  if (!RegExp(r'^[a-z_]+$').hasMatch(name)) throw ArgumentError.value(name);
  final admin = openDatabase(config, name: 'postgres');
  try {
    final found = await admin.row(
      'SELECT 1 AS yes FROM pg_database WHERE datname = @name',
      {'name': name},
    );
    if (found == null) await admin.execute('CREATE DATABASE $name');
  } finally {
    await admin.close();
  }
}

/// Выполняет новые файлы из `migrations` по порядку, каждый один раз.
/// Уже выполненный файл не менять: для изменений заводить следующий номер.
Future<List<String>> migrate(Pool<void> db) async {
  await db.execute(
    'CREATE TABLE IF NOT EXISTS migrations '
    '(name text PRIMARY KEY, at timestamptz NOT NULL DEFAULT now())',
  );
  final done = {
    for (final row in await db.rows('SELECT name FROM migrations')) row['name'],
  };
  final files = Directory('migrations').listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final applied = <String>[];
  for (final file in files) {
    final name = file.uri.pathSegments.last;
    if (!name.endsWith('.sql') || done.contains(name)) continue;
    await db.runTx((tx) async {
      await tx.execute(
        file.readAsStringSync(),
        queryMode: QueryMode.simple,
        ignoreRows: true,
      );
      await tx.rows('INSERT INTO migrations (name) VALUES (@name)', {
        'name': name,
      });
    });
    applied.add(name);
  }
  return applied;
}

/// Заполняет пустую базу тестовыми мастерами из `seed.sql`.
/// false, если мастера уже есть: тогда ничего не меняет.
Future<bool> seed(Pool<void> db) async {
  if (await db.row('SELECT 1 AS yes FROM masters LIMIT 1') != null) {
    return false;
  }
  await db.runTx(
    (tx) => tx.execute(
      File('seed.sql').readAsStringSync(),
      queryMode: QueryMode.simple,
      ignoreRows: true,
    ),
  );
  return true;
}
