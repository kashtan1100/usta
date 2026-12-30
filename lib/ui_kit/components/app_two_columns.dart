import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';

/// Сетка в две колонки, где высоту ряда задаёт содержимое.
class AppTwoColumns extends StatelessWidget {
  const AppTwoColumns({
    super.key,
    required this.children,
    this.rowGap = AppSpacing.md,
  });

  final List<Widget> children;
  final double rowGap;

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: rowGap,
      children: [
        for (var i = 0; i < children.length; i += 2)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              Expanded(child: children[i]),
              Expanded(
                child: i + 1 < children.length
                    ? children[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
      ],
    );
  }
}
