import 'package:flutter_map/flutter_map.dart';

/// Откуда берём карту. Поменять источник нужно только здесь.
///
/// Сейчас это общий сервер OpenStreetMap: он держится на пожертвования,
/// для приложения со многими людьми его использовать нельзя, могут отключить.
/// Перед настоящим запуском взять платный источник или свой сервер:
/// `flutter build ... --dart-define=MAP_TILES_URL=https://.../{z}/{x}/{y}.png`.
/// Правила: https://operations.osmfoundation.org/policies/tiles/
abstract final class AppMapTiles {
  static const url = String.fromEnvironment(
    'MAP_TILES_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  /// Так нас видит сервер карты. Только имя приложения, без данных о человеке.
  /// Браузер подставляет своё, поменять его там нельзя.
  static const userAgent = 'Usta/1.0 (uz.usta.usta)';

  /// Показывать обязательно: карту рисуют добровольцы.
  static const attribution = '© OpenStreetMap';
  static final attributionLink = Uri.parse(
    'https://www.openstreetmap.org/copyright',
  );

  static const maxZoom = 19.0;

  /// Новый на каждую карту: вместе с ней он и закрывается. Тесты подменяют,
  /// чтобы не ходить в сеть.
  static TileProvider Function() provider = () =>
      NetworkTileProvider(headers: {'User-Agent': userAgent});
}
