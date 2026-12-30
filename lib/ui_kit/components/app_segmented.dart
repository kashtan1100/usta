import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';

/// Переключение между вкладками: «Мастера» и «Работы».
class AppSegmented extends StatelessWidget {
  const AppSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;

  /// Номер выбранной вкладки, с нуля.
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        spacing: 4,
        children: [
          for (final (index, label) in labels.indexed)
            Expanded(
              child: Semantics(
                selected: index == selected,
                child: FilledButton(
                  onPressed: () => onChanged(index),
                  style: FilledButton.styleFrom(
                    backgroundColor: index == selected
                        ? AppColors.surface
                        : AppColors.primaryLight,
                    foregroundColor: index == selected
                        ? AppColors.ink
                        : AppColors.primaryDark,
                    minimumSize: const Size(0, AppSizes.touch),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: AppText.label,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.image),
                    ),
                  ),
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
