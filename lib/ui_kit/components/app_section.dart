import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';

/// Раздел экрана: заголовок, ссылка справа и содержимое.
class AppSection extends StatelessWidget {
  const AppSection({
    super.key,
    required this.title,
    required this.child,
    this.count,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final Widget child;

  /// Серое число справа: сколько всего.
  final int? count;

  /// Ссылка справа, например «Все 126».
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final actionLabel = this.actionLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      // Ссылка сама высотой 44, лишний отступ под ней не нужен.
      spacing: actionLabel == null ? AppSpacing.lg : AppSpacing.xxs,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: AppText.section),
              ),
            ),
            if (count != null)
              Text(
                '$count',
                style: AppText.body.copyWith(color: AppColors.textSecondary),
              ),
            if (actionLabel != null)
              InkWell(
                onTap: onAction,
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: AppSizes.touch,
                    minWidth: AppSizes.touch,
                  ),
                  alignment: Alignment.centerRight,
                  child: Text(
                    actionLabel,
                    style: AppText.label.copyWith(color: AppColors.primary),
                  ),
                ),
              ),
          ],
        ),
        child,
      ],
    );
  }
}
