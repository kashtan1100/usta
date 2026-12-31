import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Пустой экран или список: иконка, что случилось и что делать дальше.
class AppEmpty extends StatelessWidget {
  const AppEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
    this.action,
  });

  final AppIcons icon;
  final String title;
  final String hint;

  /// Обычно `AppButton`.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          AppIcon(icon, size: 42, color: context.colors.textSecondary),
          Text(title, style: context.text.section, textAlign: TextAlign.center),
          Text(
            hint,
            style: context.text.body.copyWith(
              color: context.colors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.lg),
              child: action,
            ),
        ],
      ),
    );
  }
}
