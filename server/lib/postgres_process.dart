import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import 'config.dart';

/// Локальный PostgreSQL: создать, запустить, остановить.
class PostgresProcess {
  PostgresProcess(this.config);

  final Config config;

  String _bin(String name) =>
      p.join(config.pgHome, 'bin', Platform.isWindows ? '$name.exe' : name);

  bool get isCreated => File(p.join(config.pgData, 'PG_VERSION')).existsSync();

  Future<bool> isRunning() async {
    final result = await Process.run(_bin('pg_isready'), [
      '-h', '127.0.0.1', '-p', '${config.dbPort}', '-q', //
    ]);
    return result.exitCode == 0;
  }

  /// Создаёт пустую базу и случайный пароль в `.env`.
  Future<void> create() async {
    if (isCreated) throw StateError('База уже есть: ${config.pgData}');
    final env = File('.env');
    if (env.existsSync() && env.readAsStringSync().contains('DB_PASSWORD=')) {
      throw StateError('В .env уже есть DB_PASSWORD, но базы нет. Проверьте.');
    }
    final random = Random.secure();
    final password = [
      for (var i = 0; i < 24; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    final temp = await Directory.systemTemp.createTemp('usta_pg');
    try {
      final passwordFile = File(p.join(temp.path, 'pw'))
        ..writeAsStringSync(password);
      await _run('initdb', [
        '-D', config.pgData, '-U', config.dbUser, '-E', 'UTF8', //
        '-A', 'scram-sha-256', '--pwfile', passwordFile.path,
        '--locale=C', '--locale-provider=builtin', '--builtin-locale=C.UTF-8',
      ]);
    } finally {
      await temp.delete(recursive: true);
    }
    // База слушает только этот компьютер.
    File(p.join(config.pgData, 'postgresql.conf')).writeAsStringSync(
      "\nlisten_addresses = '127.0.0.1'\nport = ${config.dbPort}\n",
      mode: FileMode.append,
    );
    env.writeAsStringSync(
      '# Пароли и ключи. Не отправлять в git.\n'
      'DB_PASSWORD=$password\n'
      'DEV=true\n'
      '# Вход через Telegram: ключ бота от @BotFather\n'
      'TELEGRAM_BOT_TOKEN=\n'
      '# Вход через Google: ключи из Google Cloud Console\n'
      'GOOGLE_CLIENT_ID=\n'
      'GOOGLE_CLIENT_SECRET=\n',
      mode: FileMode.append,
    );
  }

  Future<void> start() async {
    if (await isRunning()) return;
    if (!isCreated) {
      throw StateError('Базы ещё нет. Создайте её: dart run bin/db.dart init');
    }
    // detached: база продолжает работать, когда команда закончилась.
    await Process.start(_bin('pg_ctl'), [
      'start', '-D', config.pgData, //
      '-l', p.join(config.pgData, 'server.log'),
    ], mode: ProcessStartMode.detached);
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (await isRunning()) return;
    }
    throw StateError(
      'PostgreSQL не запустился, смотрите ${config.pgData}\\server.log',
    );
  }

  Future<void> stop() async {
    if (!await isRunning()) return;
    await _run('pg_ctl', ['stop', '-D', config.pgData, '-m', 'fast']);
  }

  Future<void> _run(String name, List<String> arguments) async {
    final result = await Process.run(_bin(name), arguments);
    if (result.exitCode != 0) {
      throw StateError('$name: ${result.stderr}${result.stdout}');
    }
  }
}
