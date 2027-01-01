import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf_io.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/calls.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/files.dart';
import 'package:usta_server/google.dart';
import 'package:usta_server/logins.dart';
import 'package:usta_server/payments.dart';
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
  final HttpServer socket;
  try {
    // Обычно только этот компьютер. Эмулятор Android ходит сюда по 10.0.2.2.
    socket = await HttpServer.bind(
      config.isOpenToNetwork
          ? InternetAddress.anyIPv4
          : InternetAddress.loopbackIPv4,
      config.port,
    );
  } on SocketException {
    stderr.writeln(
      'Адрес http://localhost:${config.port} занят. '
      'Скорее всего, сервер уже запущен в другом окне.',
    );
    exit(1);
  }
  final db = openDatabase(config);
  await migrate(db);
  final token = config.telegramToken;
  final telegram = token == null ? null : TelegramBot(token, Logins(db));
  if (telegram != null) unawaited(telegram.run());
  final google = GoogleLogin(config, Logins(db));
  unawaited(google.check());
  // База отключилась, пока сервер работает: запускаем её снова.
  final payments = Payments(paymentsFrom(config));
  watchOverdue(db, payments: payments, onError: PostgresProcess(config).start);
  // Сервер выключили посреди разговора: в базе он ещё идёт.
  final calls = Calls(db, config);
  await calls.closeForgotten();
  final files = Files(db, config)..watch();
  serveRequests(
    socket,
    createHandler(
      db,
      config,
      telegram: telegram,
      google: google,
      payments: payments,
      calls: calls,
      files: files,
    ),
  );
  stdout.writeln('Сервер Usta работает: http://localhost:${socket.port}');
  stdout.writeln('Не закрывайте это окно, пока смотрите приложение.');
}
