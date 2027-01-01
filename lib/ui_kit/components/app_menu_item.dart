import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_badges.dart';
import 'app_icon.dart';

/// Пункт главного меню: иконка, число на ней и подпись.
class AppMenuItem extends StatelessWidget {
  const AppMenuItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    this.count = 0,
    required this.onTap,
  });

  final AppIcons icon;
  final String label;
  final bool selected;

  /// Число на иконке: новые заявки, непрочитанные. Ноль не показываем.
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? context.colors.primary
        : context.colors.textSecondary;
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xxs,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AppIcon(icon, size: 26, color: color),
                if (count > 0)
                  Positioned(left: 14, top: -8, child: AppCountBadge(count)),
              ],
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.tiny.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
