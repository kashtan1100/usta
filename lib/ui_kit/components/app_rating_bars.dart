import 'dart:math';

import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_icon.dart';

/// Сколько каких оценок: пять строк с полосками, сверху «5».
/// Нажатие на строку выбирает её, повторное снимает выбор.
class AppRatingBars extends StatelessWidget {
  const AppRatingBars({
    super.key,
    required this.counts,
    required this.selected,
    required this.onChanged,
    required this.label,
  });

  /// Оценка и сколько раз её поставили. Чего нет, то ноль.
  final Map<int, int> counts;

  /// null: выбраны все.
  final int? selected;
  final ValueChanged<int?> onChanged;

  /// Читает экранный диктор: «Только с оценкой 5».
  final String Function(int stars) label;

  @override
  Widget build(BuildContext context) {
    final most = counts.values.fold(1, max);
    return Column(
      children: [for (var stars = 5; stars >= 1; stars--) _row(stars, most)],
    );
  }

  Widget _row(int stars, int most) {
    final count = counts[stars] ?? 0;
    final isSelected = stars == selected;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${label(stars)}: $count',
      excludeSemantics: true,
      child: Material(
        color: isSelected ? AppColors.primaryLight : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.image),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: count == 0 && !isSelected
              ? null
              : () => onChanged(isSelected ? null : stars),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.touch),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  // «1» уже остальных цифр, а полоски должны стоять ровно.
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 12),
                    child: Text('$stars', style: AppText.label),
                  ),
                  const AppIcon(AppIcons.star, size: 16),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      child: LinearProgressIndicator(
                        value: count / most,
                        minHeight: 8,
                        color: AppColors.primary,
                        backgroundColor: AppColors.track,
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 32),
                    child: Text(
                      '$count',
                      textAlign: TextAlign.end,
                      style: AppText.caption,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
