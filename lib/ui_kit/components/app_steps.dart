import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Полоска шагов анкеты: `AppSteps(current: 1, total: 3)`.
class AppSteps extends StatelessWidget {
  const AppSteps({super.key, required this.current, required this.total});

  /// Сколько шагов закрашено, с единицы.
  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$current/$total',
      child: Row(
        spacing: AppSpacing.xs,
        children: [
          for (var i = 1; i <= total; i++)
            Expanded(
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: i <= current
                      ? context.colors.primary
                      : context.colors.track,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
