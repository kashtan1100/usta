import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

/// Часы и значки телефона сверху, кнопки Android снизу. Ставить так:
///
/// ```dart
/// AnnotatedRegion(value: AppSystemBars.of(context), child: Scaffold(...))
/// ```
///
/// У `AppPage` это уже есть.
abstract final class AppSystemBars {
  /// Обычный экран: сверху фон, снизу белая панель.
  static SystemUiOverlayStyle of(BuildContext context) => _style(
    context,
    top: Theme.of(context).brightness,
    bottomColor: context.colors.surface,
  );

  /// Сверху бирюзовая шапка, снизу обычная панель.
  static SystemUiOverlayStyle header(BuildContext context) => _style(
    context,
    top: Brightness.dark,
    bottomColor: context.colors.surface,
  );

  /// Бирюзовый весь экран: звонок.
  static SystemUiOverlayStyle brand(BuildContext context) => _style(
    context,
    top: Brightness.dark,
    bottomColor: context.colors.brand,
    bottom: Brightness.dark,
  );

  /// Вверху фото. Фото светлые в любой теме, значки на них тёмные.
  /// Оборачивать само фото: оно уедет, и значки станут как у экрана.
  static SystemUiOverlayStyle photo(BuildContext context) => _style(
    context,
    top: Brightness.light,
    bottomColor: context.colors.surface,
  );

  /// [top] и [bottom]: светло или темно под значками.
  static SystemUiOverlayStyle _style(
    BuildContext context, {
    required Brightness top,
    required Color bottomColor,
    Brightness? bottom,
  }) {
    final icons = _opposite(bottom ?? Theme.of(context).brightness);
    return SystemUiOverlayStyle(
      // iPhone спрашивает, что под значками, Android какие сами значки.
      statusBarBrightness: top,
      statusBarIconBrightness: _opposite(top),
      systemNavigationBarColor: bottomColor,
      systemNavigationBarIconBrightness: icons,
    );
  }

  static Brightness _opposite(Brightness brightness) =>
      brightness == Brightness.light ? Brightness.dark : Brightness.light;
}
