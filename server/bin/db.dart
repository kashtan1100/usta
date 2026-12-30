import 'dart:io';

import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/postgres_process.dart';

/// Управление базой: `dart run bin/db.dart init|start|stop|status|seed`.
Future<void> main(List<String> arguments) async {
  final postgres = PostgresProcess(Config.load());
  try {
    switch (arguments.firstOrNull) {
      case 'init':
        await postgres.create();
        await postgres.start();
        final config = Config.load();
        await ensureDatabase(config, config.dbName);
        final db = openDatabase(config);
        stdout.writeln('Таблицы: ${await migrate(db)}');
        await db.close();
      case 'start':
        await postgres.start();
      case 'stop':
        await postgres.stop();
      case 'status':
        stdout.writeln(await postgres.isRunning() ? 'работает' : 'остановлена');
      case 'seed':
        await postgres.start();
        final db = openDatabase(postgres.config);
        await migrate(db);
        stdout.writeln(
          await seed(db)
              ? 'Тестовые мастера добавлены'
              : 'Мастера уже есть, ничего не изменилось',
        );
        await db.close();
      default:
        stdout.writeln('dart run bin/db.dart init|start|stop|status|seed');
    }
  } on StateError catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  }
}
