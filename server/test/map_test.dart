import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

void main() {
  late Pool<void> db;
  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());

  Handler app({
    String key = 'secret-key',
    Future<http.Response> Function(http.Request)? yandex,
  }) => createHandler(
    db,
    Config.load(overrides: {'DEV': 'true', 'YANDEX_MAPS_KEY': key}),
    mapClient: MockClient(yandex ?? (_) async => fail('В сеть не ходим')),
  );
  Future<Response> get(Handler app, String path) async =>
      app(Request('GET', Uri.parse('http://localhost:8090$path')));

  test('без ключа карты Яндекса нет', () async {
    final server = app(key: '');
    final about = await get(server, '/map');
    expect(await about.readAsString(), '{"yandex":false}');
    expect((await get(server, '/map/14/9902/5137')).statusCode, 404);
  });

  test('с ключом отдаём картинку, ключ остаётся на сервере', () async {
    late Uri asked;
    final server = app(
      yandex: (request) async {
        asked = request.url;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'image/png'},
        );
      },
    );
    expect(await (await get(server, '/map')).readAsString(), '{"yandex":true}');
    final tile = await get(server, '/map/14/9902/5137');
    expect(tile.headers['content-type'], 'image/png');
    expect(tile.headers['cache-control'], 'no-store');
    expect(await tile.read().expand((part) => part).toList(), [1, 2, 3]);
    expect(asked.host, 'tiles.api-maps.yandex.ru');
    expect(asked.queryParameters, {
      'apikey': 'secret-key',
      'lang': 'ru_RU',
      'l': 'map',
      'x': '9902',
      'y': '5137',
      'z': '14',
      'projection': 'web_mercator',
      'scale': '2',
    });
  });

  test(
    'ключ ещё не заработал: прежняя карта, Яндекс зря не спрашиваем',
    () async {
      var count = 0;
      final server = app(
        yandex: (_) async {
          count++;
          return http.Response('Invalid api key', 403);
        },
      );
      for (var i = 0; i < 3; i++) {
        final about = await get(server, '/map');
        expect(await about.readAsString(), '{"yandex":false}');
      }
      expect(count, 1);
    },
  );

  test('много картинок сразу: по очереди, после 429 ещё раз', () async {
    final starts = <DateTime>[];
    final refused = <Uri>{};
    var open = 0;
    var mostOpen = 0;
    final server = app(
      yandex: (request) async {
        starts.add(DateTime.now());
        if (++open > mostOpen) mostOpen = open;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        open--;
        // Каждую пятую первый раз не отдаём.
        final isRefused =
            int.parse(request.url.queryParameters['x']!) % 5 == 0 &&
            refused.add(request.url);
        return isRefused
            ? http.Response('', 429)
            : http.Response.bytes(
                [1],
                200,
                headers: {'content-type': 'image/png'},
              );
      },
    );
    final tiles = await Future.wait([
      for (var x = 0; x < 60; x++) get(server, '/map/14/$x/1'),
    ]);
    expect(tiles.map((tile) => tile.statusCode).toSet(), {200});
    expect(starts, hasLength(72));
    expect(mostOpen, 10);
    // 26-й запрос не раньше, чем через секунду после первого.
    for (var i = 25; i < starts.length; i++) {
      expect(
        starts[i].difference(starts[i - 25]).inMilliseconds,
        greaterThan(900),
      );
    }
  });

  test(
    '429 не кончается: паузы растут, потом отказ без слов о ключе',
    () async {
      final starts = <DateTime>[];
      final printed = <String>[];
      final server = app(
        yandex: (_) async {
          starts.add(DateTime.now());
          return http.Response('', 429);
        },
      );
      final response = await runZoned(
        () => get(server, '/map/14/1/1'),
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => printed.add(line),
        ),
      );
      expect(response.statusCode, 502);
      expect(starts, hasLength(4));
      for (final (i, pause) in [500, 1000, 2000].indexed) {
        expect(
          starts[i + 1].difference(starts[i]).inMilliseconds,
          inInclusiveRange(pause - 50, pause + 400),
        );
      }
      final log = printed.join('\n');
      expect(log, contains('код 429'));
      expect(log, isNot(contains('YANDEX_MAPS_KEY')));
      expect(log, isNot(contains('secret-key')));
    },
  );

  test('таких картинок не бывает: Яндекс не спрашиваем', () async {
    for (final path in ['/map/21/0/0', '/map/2/4/0', '/map/2/0/4']) {
      expect((await get(app(), path)).statusCode, 404, reason: path);
    }
  });

  test('Яндекс отказал или нет связи: ключ в ответ не попадает', () async {
    for (final yandex in <Future<http.Response> Function(http.Request)>[
      (_) async => http.Response('{"message":"Forbidden secret-key"}', 403),
      (request) async => throw http.ClientException('нет связи', request.url),
    ]) {
      final response = await get(app(yandex: yandex), '/map/2/1/1');
      expect(response.statusCode, 502);
      expect(await response.readAsString(), '{"error":"mapFailed"}');
    }
  });
}
