import 'dart:async';
import 'dart:collection';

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
/// запросы отвечает 429, и на карте остаются дыры. Бесплатно он разрешает
/// 30 запросов в секунду, берём с запасом [_perSecond]. Одновременно открыто
/// не больше [_maxOpen], лишние ждут очереди. После 429 пробуем ещё раз.
/// Предел: https://yandex.ru/maps-api/docs/tiles-api/index.html
class _Paced {
  _Paced(this._client);

  static const _perSecond = 25;
  static const _maxOpen = 10;
  static const _second = Duration(seconds: 1);

  /// Сколько ждать после каждого отказа 429. Кончились: отдаём отказ.
  static const _pauses = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
  ];

  /// На один запрос и на картинку целиком, вместе с очередью и паузами.
  static const _requestLimit = Duration(seconds: 10);
  static const _totalLimit = Duration(seconds: 20);

  final http.Client _client;

  /// Когда ушли последние запросы, включая тех, кто ещё ждёт.
  final _starts = <DateTime>[];

  int _open = 0;
  final _queue = Queue<Completer<void>>();

  /// Просит картинку. Не вышло: пробует ещё, пока есть время.
  Future<http.Response> get(Uri url) async {
    final deadline = DateTime.now().add(_totalLimit);
    for (var attempt = 0; ; attempt++) {
      final response = await _send(url, deadline);
      if (response.statusCode != 429 || attempt == _pauses.length) {
        return response;
      }
      // Место в очереди на время паузы свободно для других.
      await Future<void>.delayed(_pauses[attempt]);
    }
  }

  /// Один запрос. Одновременно идёт не больше `_maxOpen`, остальные ждут.
  Future<http.Response> _send(Uri url, DateTime deadline) async {
    if (_open == _maxOpen) {
      final place = Completer<void>();
      _queue.add(place);
      await place.future;
    } else {
      _open++;
    }
    try {
      await _turn(deadline);
      final left = deadline.difference(DateTime.now());
      return await _client
          .get(url)
          .timeout(left < _requestLimit ? left : _requestLimit);
    } finally {
      // Место сразу переходит следующему.
      if (_queue.isEmpty) {
        _open--;
      } else {
        _queue.removeFirst().complete();
      }
    }
  }

  /// Ждёт своей очереди, чтобы не превысить частоту запросов.
  Future<void> _turn(DateTime deadline) async {
    final now = DateTime.now();
    var start = now;
    if (_starts.length == _perSecond) {
      final free = _starts.first.add(_second);
      if (free.isAfter(now)) start = free;
    }
    if (!start.isBefore(deadline)) throw TimeoutException('Очередь к карте');
    if (_starts.length == _perSecond) _starts.removeAt(0);
    _starts.add(start);
    if (start.isAfter(now)) await Future<void>.delayed(start.difference(now));
  }
}

/// О каком отказе уже написали в журнал.
int? _lastWarning;

/// Одну и ту же причину говорим один раз: картинок на экране десятки.
void _warn(int status) {
  if (_lastWarning == status) return;
  _lastWarning = status;
  final hint = switch (status) {
    403 => 'Проверьте YANDEX_MAPS_KEY.',
    429 => 'Слишком много запросов, с ключом всё в порядке.',
    _ => 'Попробуйте позже.',
  };
  print('Карта Яндекса не отвечает, код $status. $hint');
}
