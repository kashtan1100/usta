import '../ui_kit/foundation/app_map_tiles.dart';
import 'api.dart';
import 'catalog.dart';

bool _known = false;
bool _asking = false;

/// Спрашивает у сервера, есть ли карта Яндекса. Нет ключа или связи:
/// остаётся OpenStreetMap. Звать, когда сервер отвечает, узнаём один раз.
Future<void> loadMapSource() async {
  if (_known || _asking || catalog.masters == null) return;
  _asking = true;
  try {
    final answer = await api.send('GET', '/map');
    if (answer case {'yandex': true}) AppMapTiles.useYandex('${api.url}/map');
    _known = true;
  } on ApiException {
    // Спросим в следующий раз.
  } finally {
    _asking = false;
  }
}
