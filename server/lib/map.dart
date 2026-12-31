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
  final sender = _Paced(client ?? http.Client());
  var works = false;
  DateTime? checked;

  // Нет ключа или Яндекс его ещё не принял: приложение показывает карту
  // OpenStreetMap. Непринятый ключ проверяем не чаще раза в две минуты.
  router.get('/map', (_) async {
    final key = config.yandexMapsKey;
    final last = checked;
    if (key != null &&
        !works &&
        (last == null || DateTime.now().difference(last).inMinutes >= 2)) {
      checked = DateTime.now();
      try {
        await _load(sender, key, '0', '0', '0');
        works = true;
      } on ApiError {
        // Причина уже в окне сервера.
      }
    }
    return json({'yandex': works});
  });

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
    final tile = await _load(sender, key, z, x, y);
    return Response.ok(
      tile.bodyBytes,
      headers: {
        'content-type': tile.headers['content-type']!,
        'cache-control': 'no-store',
      },
    );
  });
}

/// Картинка от Яндекса. Не отдал: mapFailed.
Future<http.Response> _load(
  _Paced client,
  String key,
  String z,
  String x,
  String y,
) async {
  final http.Response tile;
  try {
    tile = await client.get(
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
    );
  } catch (_) {
    // Саму ошибку не печатаем: в её тексте адрес вместе с ключом.
    throw const ApiError(502, 'mapFailed');
  }
  final type = tile.headers['content-type'] ?? '';
  if (tile.statusCode != 200 || !type.startsWith('image/')) {
    // 403: ключ неверный или ещё не заработал.
    _warn(tile.statusCode);
    throw const ApiError(502, 'mapFailed');
  }
  return tile;
}

/// Большой экран просит десятки картинок сразу, а Яндекс на слишком частые
/// запросы отвечает 429, и на карте остаются дыры. Поэтому не больше
/// [_perSecond] запросов в секунду, лишние ждут очереди.
class _Paced {
  _Paced(this._client);

  static const _perSecond = 25;
  static const _second = Duration(seconds: 1);

  final http.Client _client;

  /// Когда ушли последние запросы, включая тех, кто ещё ждёт.
  final _starts = <DateTime>[];

  Future<http.Response> get(Uri url) async {
    for (var attempt = 1; ; attempt++) {
      await _turn();
      final response = await _client
          .get(url)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 429 || attempt == 3) return response;
      await Future<void>.delayed(_second);
    }
  }

  Future<void> _turn() async {
    final now = DateTime.now();
    var start = now;
    if (_starts.length == _perSecond) {
      final free = _starts.removeAt(0).add(_second);
      if (free.isAfter(now)) start = free;
    }
    _starts.add(start);
    if (start.isAfter(now)) await Future<void>.delayed(start.difference(now));
  }
}

int? _lastWarning;

/// Одну и ту же причину говорим один раз: картинок на экране десятки.
void _warn(int status) {
  if (_lastWarning == status) return;
  _lastWarning = status;
  print('Карта Яндекса не отвечает, код $status. Проверьте YANDEX_MAPS_KEY.');
}
