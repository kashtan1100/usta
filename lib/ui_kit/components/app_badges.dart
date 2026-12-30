import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';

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
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: AppText.small.copyWith(
          color: AppColors.surface,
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
        color: accent ? AppColors.accent : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.image),
      ),
      child: Text(text, style: AppText.captionStrong),
    );
  }
}

enum AppStatusTone {
  /// Ждём ответа.
  waiting(AppColors.accent, AppColors.onAccent),

  /// Всё хорошо.
  good(AppColors.primaryLight, AppColors.primaryDark),

  /// Отказ.
  bad(AppColors.danger, AppColors.surface),

  /// Закрыто, ничего не нужно.
  neutral(AppColors.background, AppColors.textSecondary);

  const AppStatusTone(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// Состояние записи: «Ждёт ответа», «Подтверждена». Не нажимается.
class AppStatusLabel extends StatelessWidget {
  const AppStatusLabel(this.text, {super.key, required this.tone});

  final String text;
  final AppStatusTone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(AppRadius.image),
      ),
      child: Text(
        text,
        style: AppText.small.copyWith(
          color: tone.foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
