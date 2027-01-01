import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_text.dart';

/// Две темы приложения. Меняют цвета, размеры и шрифт одни и те же.
///
/// Стандартным виджетам Flutter (меню, курсор, выделение) цвета даёт
/// [ThemeData], компонентам кита и экранам: `context.colors`, `context.text`.
abstract final class AppTheme {
  static final ThemeData light = _theme(Brightness.light, AppColors.light);
  static final ThemeData dark = _theme(Brightness.dark, AppColors.dark);

  static ThemeData _theme(Brightness brightness, AppColors colors) {
    final text = AppText(colors);
    return ThemeData(
      fontFamily: AppText.family,
      // Иначе в браузере и на компьютере кнопки и чипы становятся ниже.
      visualDensity: VisualDensity.standard,
      scaffoldBackgroundColor: colors.background,
      colorScheme: ColorScheme.fromSeed(
        brightness: brightness,
        seedColor: AppColors.light.primary,
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        secondaryContainer: colors.primarySoft,
        onSecondaryContainer: colors.onPrimarySoft,
        tertiary: colors.accent,
        onTertiary: colors.onAccent,
        error: colors.danger,
        onError: colors.surface,
        surface: colors.surface,
        onSurface: colors.ink,
        onSurfaceVariant: colors.textSecondary,
      ),
      textTheme: TextTheme(
        displaySmall: text.display,
        headlineSmall: text.title,
        titleLarge: text.section,
        titleMedium: text.name,
        titleSmall: text.label,
        bodyLarge: text.input,
        bodyMedium: text.body,
        bodySmall: text.caption,
        labelLarge: AppText.button,
        labelMedium: text.small,
        labelSmall: text.tiny,
      ),
      // Здесь, а не там, где открывают: иначе уже открытое осталось бы
      // в прежней теме.
      bottomSheetTheme: BottomSheetThemeData(
        modalBackgroundColor: colors.background,
      ),
      popupMenuTheme: PopupMenuThemeData(color: colors.surface),
      snackBarTheme: SnackBarThemeData(backgroundColor: colors.inverse),
      extensions: [_AppStyle(colors, text)],
    );
  }
}

/// Цвета и тексты той темы, которая сейчас включена. Кто их взял,
/// перерисуется сам, когда тему сменят.
extension AppThemeContext on BuildContext {
  AppColors get colors => _style.colors;
  AppText get text => _style.text;

  _AppStyle get _style => Theme.of(this).extension<_AppStyle>()!;
}

/// Палитра и стили текста внутри темы Flutter.
class _AppStyle extends ThemeExtension<_AppStyle> {
  const _AppStyle(this.colors, this.text);

  final AppColors colors;
  final AppText text;

  @override
  _AppStyle copyWith() => this;

  /// Тема меняется сразу, без перехода через серое.
  @override
  _AppStyle lerp(_AppStyle? other, double t) => t < 0.5 ? this : other ?? this;
}
