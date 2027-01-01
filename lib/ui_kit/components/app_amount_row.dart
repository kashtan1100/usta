import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Строка счёта: слева за что, справа сколько. Суммы готовыми строками.
/// [isTotal]: крупный итог под чертой.
class AppAmountRow extends StatelessWidget {
  const AppAmountRow({
    super.key,
    required this.label,
    required this.value,
    this.hint,
    this.isTotal = false,
  });

  final String label;
  final String value;

  /// Мелко под подписью: «5 ч по 80 000 сум», «оплачено».
  final String? hint;
  final bool isTotal;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final row = MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: isTotal ? text.name : text.body),
                if (hint case final hint?) Text(hint, style: text.small),
              ],
            ),
          ),
          // Крупный шрифт на узком экране: сумма переносится, а не режется.
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: isTotal ? text.stat : text.label,
            ),
          ),
        ],
      ),
    );
    return isTotal
        ? DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: context.colors.track)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: row,
            ),
          )
        : row;
  }
}
