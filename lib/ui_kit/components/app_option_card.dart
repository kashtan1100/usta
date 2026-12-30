import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_icon.dart';

/// Крупный вариант выбора: «Я клиент» или «Я мастер».
class AppOptionCard extends StatelessWidget {
  const AppOptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.accent = false,
  });

  final AppIcons icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  /// Иконка на медовом фоне, а не на бирюзовом.
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            width: 2,
            color: selected ? AppColors.primary : AppColors.surface,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent ? AppColors.accent : AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: AppIcon(
                    icon,
                    size: 28,
                    color: accent ? AppColors.onAccent : AppColors.primaryDark,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.stat),
                      Text(subtitle, style: AppText.caption),
                    ],
                  ),
                ),
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? const AppIcon(
                          AppIcons.check,
                          size: 18,
                          color: AppColors.surface,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
