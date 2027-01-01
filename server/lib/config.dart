import 'dart:io';

/// Настройки сервера. Берутся из переменных окружения, потом из файла `.env`
/// рядом с `pubspec.yaml`. В `.env` лежат пароли, в git он не попадает.
class Config {
  Config._(this._values);

  factory Config.load({Map<String, String> overrides = const {}}) {
    final values = <String, String>{};
    final file = File('.env');
    if (file.existsSync()) {
      for (final line in file.readAsLinesSync()) {
        final split = line.indexOf('=');
        if (split < 1 || line.trimLeft().startsWith('#')) continue;
        values[line.substring(0, split).trim()] = _unquote(
          line.substring(split + 1).trim(),
        );
      }
    }
    return Config._({...values, ...Platform.environment, ...overrides});
  }

  final Map<String, String> _values;

  /// Ключ могли вписать в кавычках, они не его часть.
  static String _unquote(String value) {
    final isQuoted =
        value.length > 1 &&
        (value.startsWith('"') || value.startsWith("'")) &&
        value.endsWith(value[0]);
    return isQuoted ? value.substring(1, value.length - 1) : value;
  }

  /// Настройка или null, если её нет или она пустая.
  String? _optional(String key) {
    final value = _values[key]?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// Где распакован PostgreSQL и где лежат сами данные.
  String get pgHome => _optional('PG_HOME') ?? r'C:\workUniver\postgres\pgsql';
  String get pgData => _optional('PG_DATA') ?? r'C:\workUniver\postgres\data';
  int get dbPort => int.parse(_optional('DB_PORT') ?? '5432');
  String get dbName => _optional('DB_NAME') ?? 'usta';
  String get dbUser => 'usta';
  String get dbPassword =>
      _optional('DB_PASSWORD') ??
      (throw StateError(
        'Базы ещё нет. Создайте её: dart run bin/db.dart init',
      ));

  /// Где лежат фото людей. Вместе с базой это все данные сервиса.
  String get filesDir => _optional('FILES_DIR') ?? 'files';

  int get port => int.parse(_optional('PORT') ?? '8090');

  /// Пускать телефоны из той же сети. Включает `server-phone.cmd`, в `.env`
  /// не держать: в тестовом режиме войти сможет любой в этой сети.
  bool get isOpenToNetwork => _optional('OPEN_TO_NETWORK') == 'true';

  /// Тестовый режим: код входа виден прямо в приложении, СМС не отправляется.
  /// На настоящем сервере должно быть false.
  bool get isDev => _optional('DEV') == 'true';

  /// Бот для входа через Telegram, ключ выдаёт @BotFather.
  String? get telegramToken => _optional('TELEGRAM_BOT_TOKEN');

  /// Карта Яндекса, ключ Tiles API из кабинета разработчика.
  String? get yandexMapsKey => _optional('YANDEX_MAPS_KEY');

  /// Вход через Google, ключи из Google Cloud Console.
  String? get googleClientId => _optional('GOOGLE_CLIENT_ID');
  String? get googleClientSecret => _optional('GOOGLE_CLIENT_SECRET');

  /// Звонки. STUN подсказывает приложению его адрес в интернете, TURN
  /// передаёт голос, когда напрямую не соединиться. Адреса через запятую.
  List<String> get stunUrls => _list('STUN_URLS');
  List<String> get turnUrls => _list('TURN_URLS');

  /// Общий с TURN секрет (`static-auth-secret` в coturn).
  String? get turnSecret => _optional('TURN_SECRET');

  /// Настройка из нескольких значений через запятую.
  List<String> _list(String key) => [
    for (final item in (_optional(key) ?? '').split(','))
      if (item.trim().isNotEmpty) item.trim(),
  ];
}
