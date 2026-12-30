import 'dart:math';

import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';

/// Сетка, где число колонок зависит от ширины, а высота от содержимого.
///
/// Колонок столько, сколько помещается по [minItemWidth],
/// но не меньше [minColumns].
class AppGrid extends StatelessWidget {
  const AppGrid({
    super.key,
    required this.children,
    required this.minItemWidth,
    this.minColumns = 1,
    this.gap = AppSpacing.md,
    this.rowGap = AppSpacing.md,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int minColumns;
  final double gap;
  final double rowGap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fits = (constraints.maxWidth + gap) ~/ (minItemWidth + gap);
        final columns = max(minColumns, fits);
        return Column(
          spacing: rowGap,
          children: [
            for (var row = 0; row < children.length; row += columns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: gap,
                children: [
                  for (var i = row; i < row + columns; i++)
                    Expanded(
                      child: i < children.length
                          ? children[i]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}
