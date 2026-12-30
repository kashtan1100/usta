import 'package:flutter/material.dart';

import '../foundation/app_text.dart';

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
        Text(value, style: AppText.stat),
        Text(label, style: AppText.small),
      ],
    );
  }
}
