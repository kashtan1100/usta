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
