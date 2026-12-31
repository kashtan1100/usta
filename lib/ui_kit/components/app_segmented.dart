import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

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
        color: context.colors.primarySoft,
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
                        ? context.colors.segment
                        : context.colors.primarySoft,
                    foregroundColor: index == selected
                        ? context.colors.ink
                        : context.colors.onPrimarySoft,
                    minimumSize: const Size(0, AppSizes.touch),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: context.text.label,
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
