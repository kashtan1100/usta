import 'package:flutter/material.dart';

import '../foundation/app_theme.dart';

/// Показатель: крупное значение и подпись под ним.
class AppStat extends StatelessWidget {
  const AppStat({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(value, style: context.text.stat),
        Text(label, style: context.text.small),
      ],
    );
  }
}
