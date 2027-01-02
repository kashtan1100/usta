import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Команда `.\run-two`: два окна размером с телефон, клиент и мастер,
/// с одним сервером и одной базой.
///
/// Раздаёт готовую сборку, а не `flutter run`: отладка Flutter держит только
/// одно окно, второе остаётся пустым. Всё, что нужно для проверки вдвоём,
/// добавляется к странице здесь, в приложении и настоящей сборке этого нет.
Future<void> main() => RunTwo().run();

/// Одно окно. У каждого своя папка Chrome, поэтому вход и тема раздельные.
class Phone {
  Phone(this.role, this.name, this.number);

  /// Как роль называется в приложении (`UserRole`).
  final String role;
  final String name;

  /// Номер для подсказки в заголовке, пока не вошли.
  final String number;

  /// null, пока окно закрыто.
  Process? window;
}

class RunTwo {
  /// Всегда один: к нему привязано хранилище браузера.
  static const _port = 8771;
  static const _pingPath = '/run-two/ping';
  static const _eventsPath = '/run-two/events';

  /// Рамка окна Chrome вокруг страницы 390 на 844.
  static const _width = 406;
  static const _height = 883;
  static const _gap = 24;

  final _phones = [
    Phone('client', 'Клиент', '90 111 22 33'),
    Phone('master', 'Мастер', '90 000 00 01'),
  ];

  // Команду запускают из папки проекта, это делает run-two.cmd.
  final _root = Directory.current.path;

  /// Не в `build`, чтобы её не приняли за настоящую.
  late final _site = Directory('$_root\\build\\web_two');

  /// Не в `build` и не в `.dart_tool`: их стирает `flutter clean`.
  late final _profiles = '$_root\\.run-two';

  final _pages = <HttpResponse>{};
  Process? _build;
  int? _serverPid;
  bool _isBusy = true;
  bool _isClosing = false;

  Future<void> run() async {
    try {
      await _listen();
    } on SocketException {
      _say(await _whoIsHere());
      await _exit(1);
    }
    unawaited(_watch());
    _listenKeys();

    final chrome = _findChrome();
    if (chrome == null) {
      _say('Не нашёл Google Chrome. Установите его и повторите команду.');
      await _close(1);
      return;
    }
    await _startServer();
    await _refresh(chrome);
    _keys.stream.listen((_) => _refresh(chrome));
  }

  // Раздача страниц

  late HttpServer _socket;

  Future<void> _listen() async {
    _socket = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
    _socket.listen(_answer);
  }

  /// На Windows раздача иногда перестаёт принимать соединения, и в окнах
  /// пропадают картинки. Спрашиваем сами себя и, если молчим, открываем порт
  /// заново. Страницы переподключаются сами.
  Future<void> _watch() async {
    while (!_isClosing) {
      await Future<void>.delayed(const Duration(seconds: 5));
      if (_isClosing || await _isAlive()) continue;
      try {
        await _socket.close(force: true);
        await _listen();
      } on Exception {
        // Порт ещё не освободился: попробуем через пять секунд.
      }
    }
  }

  Future<bool> _isAlive() async {
    final client = HttpClient();
    try {
      return await (() async {
        final request = await client.get('127.0.0.1', _port, _pingPath);
        final response = await request.close();
        return await utf8.decodeStream(response) == _pingPath;
      })().timeout(const Duration(seconds: 3));
    } on Exception {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  // Клавиши

  final _keys = StreamController<void>();

  void _listenKeys() {
    if (stdin.hasTerminal) {
      stdin.echoMode = false;
      stdin.lineMode = false;
    }
    stdin.listen((bytes) {
      // 0, а не буква: работает в любой раскладке. Esc Windows не передаёт.
      if (bytes.contains(48)) {
        _close(0);
      } else if (bytes.contains(13) || bytes.contains(10)) {
        if (!_isBusy) _keys.add(null);
      }
    });
    ProcessSignal.sigint.watch().listen((_) => _close(0));
    // Окно команды закрыли крестиком.
    ProcessSignal.sighup.watch().listen((_) => _close(0));
  }

  // Сервер и сборка

  Future<void> _startServer() async {
    final temp = await Directory.systemTemp.createTemp('usta_two');
    final pidFile = File('${temp.path}\\pid');
    try {
      final starting = await Process.start('cmd', [
        '/c', 'tool\\server_up.cmd', pidFile.path, //
      ], mode: ProcessStartMode.inheritStdio);
      _starting = pidFile;
      final code = await starting.exitCode;
      _readServerPid();
      // Окно с причиной остаётся открытым.
      _serverPid = code == 0 ? _serverPid : null;
      if (code != 0 && !_isClosing) await _close(1);
    } finally {
      _starting = null;
      await temp.delete(recursive: true);
    }
  }

  /// Файл с номером процесса, пока сервер ещё запускается.
  File? _starting;

  void _readServerPid() {
    final file = _starting;
    if (file == null || !file.existsSync()) return;
    _serverPid = int.tryParse(file.readAsStringSync().trim());
  }

  Future<void> _refresh(String chrome) async {
    if (_isClosing) return;
    _isBusy = true;
    _say('Собираю приложение, это около минуты...');
    final watch = Stopwatch()..start();
    final build = _build = await Process.start('cmd', [
      '/c', 'flutter', 'build', 'web', '-o', 'build/web_two', //
      // Так собирается быстрее всего.
      '--profile', '-O0', '--no-tree-shake-icons', '--no-wasm-dry-run',
      // Окна открываются и без интернета, старая версия нигде не застревает.
      '--no-web-resources-cdn', '--pwa-strategy=none',
    ]);
    final output = StringBuffer();
    const decoder = Utf8Decoder(allowMalformed: true);
    await Future.wait([
      build.stdout.transform(decoder).forEach(output.write),
      build.stderr.transform(decoder).forEach(output.write),
    ]);
    final code = await build.exitCode;
    _build = null;
    if (_isClosing) return;

    if (code != 0) {
      // Внутренности самого Flutter только прячут причину.
      final inner = RegExp(r'^(#\d+ |<asynchronous suspension>)');
      final reason = const LineSplitter()
          .convert('$output')
          .where((line) => !line.startsWith(inner));
      _say('\n${reason.join('\n').trim()}\n');
      _say('Приложение не собралось, причина выше.');
      _say('Исправьте и нажмите Enter. Закрыть всё: 0.');
    } else {
      _reloadPages();
      final isFirst = _phones.every((phone) => phone.window == null);
      await _openWindows(chrome);
      _say('Готово за ${watch.elapsed.inSeconds} с.');
      if (isFirst) _explain();
      _say('Обновить оба окна после правок: Enter. Закрыть всё: 0.');
    }
    _isBusy = false;
  }

  void _explain() {
    _say('');
    _say('  Клиент, слева: войти можно с любым номером, кроме тестовых.');
    _say('  Мастер, справа: тестовые номера от 90 000 00 01 до 90 000 00 04.');
    _say('  Код входа виден прямо в приложении.');
    _say('  Вход запоминается, в следующий раз входить не нужно.');
    _say('');
  }

  // Окна

  String? _findChrome() {
    for (final name in ['ProgramFiles', 'ProgramFiles(x86)', 'LOCALAPPDATA']) {
      final folder = Platform.environment[name];
      final path = '$folder\\Google\\Chrome\\Application\\chrome.exe';
      if (folder != null && File(path).existsSync()) return path;
    }
    return null;
  }

  /// Открывает закрытые окна рядом, посередине экрана.
  Future<void> _openWindows(String chrome) async {
    final closed = _phones.where((phone) => phone.window == null).toList();
    if (closed.isEmpty) return;

    // Прошлую команду могли прервать, и её окна остались. Обычный Chrome
    // не трогаем: ищем только по своей папке.
    final folders = [for (final phone in closed) "'${_folder(phone)}'"];
    final found = await _powershell(
      'Add-Type -AssemblyName System.Windows.Forms;'
      r'$a = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea;'
      r'"$($a.X) $($a.Y) $($a.Width) $($a.Height)";'
      '\$folders = ${folders.join(',')};'
      "Get-CimInstance Win32_Process -Filter \"Name='chrome.exe'\" |"
      r' Where-Object { $c = $_.CommandLine; $c -and $c -notmatch "--type=" -and'
      r' ($folders | Where-Object { $c.Contains($_) }) } |'
      r' ForEach-Object { $_.ProcessId }',
    );
    final lines = const LineSplitter().convert(found.trim());
    await Future.wait([
      for (final line in lines.skip(1)) _closeWindow(int.parse(line)),
    ]);

    final area = lines.first.split(' ').map(int.parse).toList();
    final [left, top, width, height] = area;
    final windowHeight = _height < height ? _height : height;
    final start = left + (width - _width * 2 - _gap) ~/ 2;
    for (final phone in closed) {
      final x = start + _phones.indexOf(phone) * (_width + _gap);
      final y = top + (height - windowHeight) ~/ 2;
      final window = await Process.start(chrome, [
        '--app=http://localhost:$_port/${phone.role}',
        '--user-data-dir=${_folder(phone)}',
        '--window-size=$_width,$windowHeight',
        '--window-position=$x,$y',
        '--no-first-run', '--no-default-browser-check', '--lang=ru', //
        '--disable-background-mode', '--hide-crash-restore-bubble',
        '--disable-features=Translate',
      ]);
      phone.window = window;
      unawaited(window.stdout.drain<void>());
      unawaited(window.stderr.drain<void>());
      unawaited(
        window.exitCode.then((_) {
          phone.window = null;
          if (_isClosing || _isBusy) return;
          _say('Окно «${phone.name}» закрыто. Открыть снова: Enter.');
        }),
      );
    }
  }

  String _folder(Phone phone) => '$_profiles\\${phone.role}';

  /// Сначала вежливо, чтобы Chrome успел сохранить вход.
  Future<void> _closeWindow(int pid) async {
    await Process.run('taskkill', ['/PID', '$pid']);
    for (var i = 0; i < 15; i++) {
      final left = await Process.run('tasklist', [
        '/FI', 'PID eq $pid', '/FI', 'IMAGENAME eq chrome.exe', '/NH', //
      ]);
      if (!'${left.stdout}'.contains('chrome.exe')) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await Process.run('taskkill', ['/PID', '$pid', '/T', '/F']);
  }

  // Страницы

  void _reloadPages() {
    for (final page in _pages) {
      page.write('data: reload\n\n');
    }
  }

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'mjs': 'text/javascript; charset=utf-8',
    'json': 'application/json; charset=utf-8',
    'wasm': 'application/wasm',
    'svg': 'image/svg+xml',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'webp': 'image/webp',
    'ttf': 'font/ttf',
    'otf': 'font/otf',
  };

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path;
      if (path == _pingPath) {
        response.write(_pingPath);
        await response.close();
        return;
      }
      if (path == _eventsPath) {
        _listenPage(response);
        return;
      }

      response.headers.set('cache-control', 'no-store');
      final parts = request.uri.pathSegments;
      final phone = _phones.where((phone) => path == '/${phone.role}');
      final file = File(
        '${_site.path}\\${phone.isEmpty ? parts.join('\\') : 'index.html'}',
      );
      final isInside = !parts.any(
        (part) => part.contains(RegExp(r'\.\.|[\\:]')),
      );
      if (!isInside || !file.existsSync()) {
        response.statusCode = 404;
      } else {
        final type = _types[file.path.split('.').last];
        if (type != null) response.headers.set('content-type', type);
        if (phone.isEmpty) {
          await response.addStream(file.openRead());
        } else {
          final page = await file.readAsString();
          response.write(
            page.replaceFirst('<head>', '<head>${_script(phone.first)}'),
          );
        }
      }
      await response.close();
    } on IOException {
      // Страницу закрыли, не дождавшись ответа.
    }
  }

  /// Держит связь со страницей, чтобы сказать ей обновиться.
  void _listenPage(HttpResponse response) {
    response.bufferOutput = false;
    response.headers.set('content-type', 'text/event-stream');
    response.write(': ok\n\n');
    _pages.add(response);
    unawaited(
      response.done.then<void>(
        (_) => _pages.remove(response),
        onError: (_) => _pages.remove(response),
      ),
    );
  }

  /// Клиент сразу попадает на главную. Мастер начинает с «Кто вы?», где
  /// «Я мастер» уже выбран: оттуда самый короткий путь ко входу.
  String _script(Phone phone) {
    final names = {for (final phone in _phones) phone.role: phone.name};
    return '''
<script>
(function () {
  var names = ${jsonEncode(names)};
  // Так хранит настройки shared_preferences.
  function read(key) {
    try { return JSON.parse(localStorage.getItem('flutter.' + key)); }
    catch (e) { return null; }
  }
  if ('${phone.role}' === 'client' && !read('role')) {
    localStorage.setItem('flutter.role', '"client"');
  }
  setInterval(function () {
    var title = names[read('role')] || '${phone.name}';
    if (!read('token')) title += ', вход: ${phone.number}';
    if (document.title !== title) document.title = title;
  }, 300);
  new EventSource('$_eventsPath').onmessage = function () { location.reload(); };
})();
</script>''';
  }

  // Конец

  /// Останавливает только своё. База продолжает работать.
  Future<void> _close(int code) async {
    if (_isClosing) return;
    _isClosing = true;
    _say('Закрываю окна...');
    _readServerPid();
    final server = _serverPid;
    await Future.wait([
      for (final phone in _phones)
        if (phone.window case final window?) _closeWindow(window.pid),
      if (_build case final build?)
        Process.run('taskkill', ['/PID', '${build.pid}', '/T', '/F']),
      // Номер мог достаться другой программе, если окно сервера уже закрыли.
      if (server != null)
        Process.run('taskkill', [
          '/PID', '$server', '/FI', 'IMAGENAME eq cmd.exe', '/T', '/F', //
        ]),
    ]);
    if (stdin.hasTerminal) {
      stdin.lineMode = true;
      stdin.echoMode = true;
    }
    if (server != null) _say('Сервер остановлен, база работает.');
    await _exit(code);
  }

  /// Порт занят: нами же или чужой программой.
  Future<String> _whoIsHere() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.get('localhost', _port, _pingPath);
      final response = await request.close().timeout(
        const Duration(seconds: 2),
      );
      if (await utf8.decodeStream(response) == _pingPath) {
        return 'Команда уже запущена в другом окне. '
            'Обновить окна приложения: Enter там, закрыть: 0.';
      }
    } on Exception {
      // Отвечает не наша программа.
    }
    final name = await _powershell(
      '(Get-Process -Id (Get-NetTCPConnection -State Listen '
      '-LocalPort $_port)[0].OwningProcess).ProcessName',
    );
    return 'Порт $_port занят другой программой'
        '${name.trim().isEmpty ? '' : ': ${name.trim()}'}. '
        'Закройте её и повторите команду.';
  }

  Future<String> _powershell(String command) async {
    final result = await Process.run('powershell', [
      '-NoProfile', '-NonInteractive', '-Command', command, //
    ]);
    return '${result.stdout}';
  }

  /// Не `stdout.writeln`: пока в окне команды выделен текст, Windows держит
  /// вывод, и программа замерла бы вместе с раздачей страниц.
  void _say(String text) => _output.writeln(text);

  late final _output = stdout.nonBlocking..encoding = utf8;

  /// Выходит, дописав последние строки. Текст выделен: не ждём.
  Future<Never> _exit(int code) async {
    try {
      await _output.flush().timeout(const Duration(seconds: 1));
    } on Object {
      // Окна уже нет.
    }
    exit(code);
  }
}
