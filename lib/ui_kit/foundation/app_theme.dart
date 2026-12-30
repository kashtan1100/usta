import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_text.dart';

/// Тема для стандартных виджетов Flutter: диалогов, календаря, меню.
/// Компоненты кита берут стили напрямую из AppColors и AppText.
abstract final class AppTheme {
  static final ThemeData light = ThemeData(
    fontFamily: AppText.family,
    // Иначе в браузере и на компьютере кнопки и чипы становятся ниже.
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: AppColors.surface,
      secondaryContainer: AppColors.primaryLight,
      onSecondaryContainer: AppColors.primaryDark,
      tertiary: AppColors.accent,
      onTertiary: AppColors.onAccent,
      error: AppColors.danger,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.textSecondary,
    ),
    textTheme: const TextTheme(
      displaySmall: AppText.display,
      headlineSmall: AppText.title,
      titleLarge: AppText.section,
      titleMedium: AppText.name,
      titleSmall: AppText.label,
      bodyLarge: AppText.input,
      bodyMedium: AppText.body,
      bodySmall: AppText.caption,
      labelLarge: AppText.button,
      labelMedium: AppText.small,
      labelSmall: AppText.tiny,
    ),
  );
}
