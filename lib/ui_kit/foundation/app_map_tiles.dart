import 'package:flutter_map/flutter_map.dart';

/// Откуда берём карту. Поменять источник нужно только здесь.
///
/// Есть ключ в `server/.env`: Яндекс через наш сервер, см. [useYandex].
/// Нет ключа: общий сервер OpenStreetMap. Он держится на пожертвования,
/// для приложения со многими людьми его использовать нельзя, могут отключить.
/// Правила: https://operations.osmfoundation.org/policies/tiles/
///
/// Другой источник важнее обоих:
/// `flutter build ... --dart-define=MAP_TILES_URL=https://.../{z}/{x}/{y}.png`.
abstract final class AppMapTiles {
  static const _custom = String.fromEnvironment('MAP_TILES_URL');
  static String? _yandex;

  /// [base]: адрес нашего сервера, картинки лежат в `[base]/z/x/y`.
  static void useYandex(String base) {
    if (_custom.isEmpty) _yandex = '$base/{z}/{x}/{y}';
  }

  /// Для тестов.
  static void reset() => _yandex = null;

  static bool get isYandex => _yandex != null;

  static String get url =>
      _yandex ??
      (_custom.isEmpty
          ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'
          : _custom);

  /// Так нас видит сервер карты. Только имя приложения, без данных о человеке.
  /// Браузер подставляет своё, поменять его там нельзя.
  static const userAgent = 'Usta/1.0 (uz.usta.usta)';

  /// Показывать обязательно. Яндекс перед запуском просит ещё и свой логотип.
  static String get attribution => isYandex ? '© Яндекс' : '© OpenStreetMap';
  static Uri get attributionLink => Uri.parse(
    isYandex
        ? 'https://yandex.ru/legal/maps_api/'
        : 'https://www.openstreetmap.org/copyright',
  );

  /// Карту Яндекса по его условиям менять нельзя: в тёмной теме она светлая.
  static bool get canRecolor => !isYandex;

  static const maxZoom = 19.0;

  /// Новый на каждую карту: вместе с ней он и закрывается. Тесты подменяют,
  /// чтобы не ходить в сеть.
  static TileProvider Function() provider = () => NetworkTileProvider(
    headers: {'User-Agent': userAgent},
    // Сохранять свои картинки на устройстве Яндекс не разрешает.
    cachingProvider: isYandex ? const DisabledMapCachingProvider() : null,
  );
}
