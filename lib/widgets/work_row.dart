import 'package:flutter/material.dart';

import '../models/work.dart';
import '../ui_kit/ui_kit.dart';

/// Строка с работой: маленькое фото, пояснение и название.
/// Без фона: отдельной строкой класть в `AppCard`.
class WorkRow extends StatelessWidget {
  const WorkRow({
    super.key,
    required this.work,
    required this.caption,
    this.arrow = true,
  });

  final Work work;

  /// Почему она здесь: «Вы спрашиваете о работе».
  final String caption;

  /// Стрелка справа, если нажатие открывает работу.
  final bool arrow;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpacing.lg,
    children: [
      SizedBox(
        width: 60,
        child: AppImage(work.image, height: 60, radius: AppRadius.image),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(caption, style: context.text.small),
            Text(
              work.title,
              style: AppText.button.copyWith(color: context.colors.ink),
            ),
          ],
        ),
      ),
      if (arrow)
        AppIcon(AppIcons.next, size: 20, color: context.colors.textSecondary),
    ],
  );
}
