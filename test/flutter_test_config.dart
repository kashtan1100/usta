import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/ui_kit/ui_kit.dart';

/// Подключает настоящий шрифт ко всем тестам. Без этого Flutter рисует
/// широкие квадраты, и тесты вёрстки ругаются на то, чего на экране нет.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final font = FontLoader(AppText.family)
    ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
  await font.load();
  AppMapTiles.provider = _NoTiles.new;
  await testMain();
}

/// Карта в тестах не ходит в сеть: вместо плиток прозрачная точка.
class _NoTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}
