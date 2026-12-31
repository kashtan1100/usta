import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'config.dart';
import 'http.dart';

/// Карта Яндекса (Tiles API). Картинки идут через сервер: ключ не попадает
/// в приложение, и браузер не блокирует чужой адрес.
///
/// По условиям Яндекса картинки не сохраняем и не меняем.
/// Описание: https://yandex.ru/maps-api/docs/tiles-api/request.html
void addMapRoutes(Router router, Config config, {http.Client? client}) {
  final sender = client ?? http.Client();

  // Нет ключа: приложение показывает карту OpenStreetMap.
  router.get('/map', (_) => json({'yandex': config.yandexMapsKey != null}));

  router.get('/map/<z|[0-9]{1,2}>/<x|[0-9]{1,7}>/<y|[0-9]{1,7}>', (
    _,
    String z,
    String x,
    String y,
  ) async {
    final key = config.yandexMapsKey;
    final zoom = int.parse(z);
    final size = 1 << zoom;
    if (key == null ||
        zoom > 20 ||
        int.parse(x) >= size ||
        int.parse(y) >= size) {
      throw ApiError.notFound;
    }
    final http.Response tile;
    try {
      tile = await sender
          .get(
            Uri.https('tiles.api-maps.yandex.ru', '/v1/tiles/', {
              'apikey': key,
              'lang': 'ru_RU',
              'l': 'map',
              'x': x,
              'y': y,
              'z': z,
              // Без этого картинки для другой проекции, и всё съедет.
              'projection': 'web_mercator',
              // Вдвое больше точек: на телефонах надписи чёткие.
              'scale': '2',
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Саму ошибку не печатаем: в её тексте адрес вместе с ключом.
      throw const ApiError(502, 'mapFailed');
    }
    final type = tile.headers['content-type'] ?? '';
    if (tile.statusCode != 200 || !type.startsWith('image/')) {
      // 403: ключ неверный или ещё не заработал, на это нужно до 15 минут.
      _warn(tile.statusCode);
      throw const ApiError(502, 'mapFailed');
    }
    return Response.ok(
      tile.bodyBytes,
      headers: {'content-type': type, 'cache-control': 'no-store'},
    );
  });
}

int? _lastWarning;

/// Одну и ту же причину говорим один раз: картинок на экране десятки.
void _warn(int status) {
  if (_lastWarning == status) return;
  _lastWarning = status;
  print('Карта Яндекса не отвечает, код $status. Проверьте YANDEX_MAPS_KEY.');
}
