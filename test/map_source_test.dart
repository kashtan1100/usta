import 'package:flutter_test/flutter_test.dart';
import 'package:usta/ui_kit/ui_kit.dart';

void main() {
  tearDown(AppMapTiles.reset);

  test('без ключа карта OpenStreetMap', () {
    expect(AppMapTiles.url, contains('openstreetmap.org'));
    expect(AppMapTiles.attribution, contains('OpenStreetMap'));
    expect(AppMapTiles.canRecolor, isTrue);
  });

  test('карта Яндекса идёт через наш сервер, и её не перекрашиваем', () {
    AppMapTiles.useYandex('http://localhost:8090/map');
    expect(AppMapTiles.url, 'http://localhost:8090/map/{z}/{x}/{y}');
    expect(AppMapTiles.attribution, contains('Яндекс'));
    expect(AppMapTiles.canRecolor, isFalse);
  });
}
