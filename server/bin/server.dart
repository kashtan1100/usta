import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf_io.dart';
import 'package:usta_server/bookings.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/logins.dart';
import 'package:usta_server/postgres_process.dart';
import 'package:usta_server/server.dart';
import 'package:usta_server/telegram.dart';

/// Запускает базу, если она спит, обновляет таблицы и отвечает приложению.
Future<void> main() async {
  final config = Config.load();
  try {
    await PostgresProcess(config).start();
  } on StateError catch (error) {
    stderr.writeln(error.message);
    exit(1);
  }
  final db = openDatabase(config);
  await migrate(db);
  final token = config.telegramToken;
  final telegram = token == null ? null : TelegramBot(token, Logins(db));
  if (telegram != null) unawaited(telegram.run());
  watchOverdue(db);
  // Только этот компьютер. Эмулятор Android ходит сюда по адресу 10.0.2.2.
  final server = await serve(
    createHandler(db, config, telegram: telegram),
    InternetAddress.loopbackIPv4,
    config.port,
  );
  stdout.writeln('Сервер Usta: http://localhost:${server.port}');
}
