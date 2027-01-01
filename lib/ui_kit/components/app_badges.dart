import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Кружок с числом: непрочитанные сообщения.
class AppCountBadge extends StatelessWidget {
  const AppCountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: context.colors.primary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: context.text.small.copyWith(
          color: context.colors.onPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Метка поверх фото: «До» белая, «После» медовая ([accent]).
class AppPhotoLabel extends StatelessWidget {
  const AppPhotoLabel(this.text, {super.key, this.accent = false});

  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: accent ? context.colors.accent : AppColors.photoLabel,
        borderRadius: BorderRadius.circular(AppRadius.image),
      ),
      child: Text(
        text,
        style: context.text.captionStrong.copyWith(
          color: AppColors.onPhotoLabel,
        ),
      ),
    );
  }
}

/// Цвет метки состояния, по смыслу.
enum AppStatusTone {
  /// Ждём ответа.
  waiting,

  /// Всё хорошо.
  good,

  /// Отказ.
  bad,

  /// Закрыто, ничего не нужно.
  neutral;

  /// Фон и то, что на нём.
  (Color, Color) of(AppColors colors) => switch (this) {
    waiting => (colors.accent, colors.onAccent),
    good => (colors.primarySoft, colors.onPrimarySoft),
    bad => (colors.dangerFill, colors.onDanger),
    neutral => (colors.background, colors.textSecondary),
  };
}

/// Состояние записи: «Ждёт ответа», «Подтверждена». Не нажимается.
class AppStatusLabel extends StatelessWidget {
  const AppStatusLabel(this.text, {super.key, required this.tone});

  final String text;
  final AppStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = tone.of(context.colors);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.image),
      ),
      child: Text(
        text,
        style: context.text.small.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
