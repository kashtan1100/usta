import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import 'config.dart';

/// Локальный PostgreSQL: создать, запустить, остановить.
class PostgresProcess {
  PostgresProcess(this.config);

  final Config config;

  /// Путь к программе PostgreSQL.
  String _bin(String name) =>
      p.join(config.pgHome, 'bin', Platform.isWindows ? '$name.exe' : name);

  /// Папка с данными уже создана.
  bool get isCreated => File(p.join(config.pgData, 'PG_VERSION')).existsSync();

  /// База запущена и принимает запросы.
  Future<bool> isRunning() async => await _state() == _ready;

  /// Ответ `pg_isready`: 0 готова, 1 ещё запускается, 2 не отвечает.
  Future<int> _state() async {
    final result = await Process.run(_bin('pg_isready'), [
      '-h', '127.0.0.1', '-p', '${config.dbPort}', '-q', //
    ]);
    return result.exitCode;
  }

  static const _ready = 0;
  static const _starting = 1;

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
      'GOOGLE_CLIENT_SECRET=\n'
      '# Карта Яндекса: ключ Tiles API, https://developer.tech.yandex.ru\n'
      'YANDEX_MAPS_KEY=\n',
      mode: FileMode.append,
    );
  }

  /// Запускает базу, если она не работает.
  Future<void> start() async {
    final state = await _state();
    if (state == _ready) return;
    if (!isCreated) {
      throw StateError('Базы ещё нет. Создайте её: dart run bin/db.dart init');
    }
    if (state != _starting) {
      await _launch(p.join(config.pgData, 'server.log'));
    }
    // Компьютер выключили вместе с базой: сначала она проверяет свои файлы,
    // на это уходит минута и больше. Пока отвечает «запускаюсь», ждём.
    final watch = Stopwatch()..start();
    var silent = 0;
    var isTold = false;
    while (silent < 60 && watch.elapsed < const Duration(minutes: 10)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      switch (await _state()) {
        case _ready:
          return;
        case _starting:
          silent = 0;
        default:
          silent++;
      }
      if (!isTold && watch.elapsed > const Duration(seconds: 5)) {
        isTold = true;
        stdout.writeln('База запускается, это может занять пару минут...');
      }
    }
    throw StateError(
      'PostgreSQL не запустился, смотрите ${config.pgData}\\server.log',
    );
  }

  /// База продолжает работать, когда команда закончилась.
  Future<void> _launch(String log) async {
    if (!Platform.isWindows) {
      await Process.start(_bin('pg_ctl'), [
        'start', '-D', config.pgData, '-l', log, //
      ], mode: ProcessStartMode.detached);
      return;
    }
    // Своя скрытая консоль. Иначе Ctrl+C или закрытое окно, из которого
    // запустили сервер, останавливают и базу.
    String quote(String text) => "'${text.replaceAll("'", "''")}'";
    final arguments = 'start -D "${config.pgData}" -l "$log"';
    await Process.run('powershell', [
      '-NoProfile', '-NonInteractive', '-Command', //
      'Start-Process -WindowStyle Hidden -FilePath ${quote(_bin('pg_ctl'))} '
          '-ArgumentList ${quote(arguments)}',
    ]);
  }

  /// Останавливает базу, не теряя записанного.
  Future<void> stop() async {
    if (!await isRunning()) return;
    await _run('pg_ctl', ['stop', '-D', config.pgData, '-m', 'fast']);
  }

  /// Запускает программу PostgreSQL и ждёт её. Ошибка: исключение.
  Future<void> _run(String name, List<String> arguments) async {
    final result = await Process.run(_bin(name), arguments);
    if (result.exitCode != 0) {
      throw StateError('$name: ${result.stderr}${result.stdout}');
    }
  }
}
