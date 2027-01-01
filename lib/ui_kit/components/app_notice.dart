import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_badges.dart';

/// Заметный блок с важным: предупреждение, которое нельзя пропустить.
/// Не нажимается. Обычные пояснения писать простым текстом, иначе
/// предупреждения перестанут замечать.
class AppNotice extends StatelessWidget {
  const AppNotice({
    super.key,
    required this.title,
    this.text,
    this.tone = AppStatusTone.waiting,
  });

  final String title;
  final String? text;
  final AppStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = tone.of(context.colors);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.xxs,
          children: [
            Text(
              title,
              style: context.text.label.copyWith(
                color: foreground,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (text case final text?)
              Text(text, style: context.text.body.copyWith(color: foreground)),
          ],
        ),
      ),
    );
  }
}
