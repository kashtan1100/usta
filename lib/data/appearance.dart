import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Какую тему выбрал человек. Лежит только на устройстве и к аккаунту
/// не относится: выход её не сбрасывает.
final appearance = Appearance();

/// Выбранная тема: светлая, тёмная или как в телефоне.
class Appearance extends ChangeNotifier {
  /// Этот же ключ читает `web/index.html`, чтобы фон был верным сразу.
  static const _key = 'theme';

  /// Android запоминает тему сам и берёт её для заставки. См. MainActivity.
  static const _channel = MethodChannel('uz.usta.usta/theme');

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  /// Вспоминает выбор. Звать один раз до первого экрана.
  Future<void> restore() async {
    final storage = await SharedPreferences.getInstance();
    _mode =
        ThemeMode.values.asNameMap()[storage.getString(_key)] ??
        ThemeMode.system;
    unawaited(_tellAndroid());
    notifyListeners();
  }

  /// Меняет тему сразу и запоминает на устройстве.
  Future<void> choose(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    unawaited(_tellAndroid());
    final storage = await SharedPreferences.getInstance();
    await storage.setString(_key, mode.name);
  }

  /// Говорит тему системе: от неё зависит цвет заставки при запуске.
  Future<void> _tellAndroid() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('set', _mode.name);
    } on MissingPluginException {
      // Тесты: Android рядом нет.
    } on PlatformException {
      // Заставка останется в теме телефона, приложению это не мешает.
    }
  }
}
