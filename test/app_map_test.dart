import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/l10n/translations.dart';
import 'package:usta/ui_kit/ui_kit.dart';

/// Помнит, что его закрыли, и просили ли плитки после этого.
class _Tiles extends TileProvider {
  bool closed = false;
  bool usedClosed = false;
  int loaded = 0;
  final zooms = <int>{};

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    usedClosed |= closed;
    loaded++;
    zooms.add(coordinates.z);
    return MemoryImage(TileProvider.transparentImage);
  }

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }
}

void main() {
  testWidgets('карта сразу открывается там, где видны все точки', (
    tester,
  ) async {
    rootBundle.clear();
    final before = AppMapTiles.provider;
    addTearDown(() => AppMapTiles.provider = before);
    final tiles = _Tiles();
    AppMapTiles.provider = () => tiles;
    final controller = MapController();
    addTearDown(controller.dispose);
    const points = [LatLng(41.22, 69.22), LatLng(41.36, 69.28)];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          Translations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        locale: const Locale('ru'),
        supportedLocales: Translations.supportedLocales,
        home: AppMap(
          center: points.first,
          zoom: 6,
          label: 'Карта',
          fit: points,
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final camera = controller.camera;
    expect(points.every(camera.visibleBounds.contains), isTrue);
    expect(camera.zoom, greaterThan(10));
    // Прыжок после открытия терял плитки: масштаб один с первого кадра.
    expect(tiles.zooms, {camera.zoom.round()});
  });

  testWidgets('карту в карточке передвинули: плитки из нового источника', (
    tester,
  ) async {
    rootBundle.clear();
    final before = AppMapTiles.provider;
    addTearDown(() => AppMapTiles.provider = before);
    final all = <_Tiles>[];
    AppMapTiles.provider = () {
      all.add(_Tiles());
      return all.last;
    };

    Widget map({LatLng? area}) => MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: const [
        Translations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      locale: const Locale('ru'),
      supportedLocales: Translations.supportedLocales,
      home: AppMap(
        center: area ?? const LatLng(41.2756, 69.2034),
        label: 'Карта',
        area: area,
        interactive: false,
      ),
    );
    await tester.pumpWidget(map(area: const LatLng(41.28, 69.2)));
    await tester.pumpAndSettle();
    await tester.pumpWidget(map());
    await tester.pumpAndSettle();
    expect(all, hasLength(2));
    expect(all.first.closed, isTrue);
    expect(all.last.loaded, isPositive);
    expect(all.any((tiles) => tiles.usedClosed), isFalse);
  });
}
