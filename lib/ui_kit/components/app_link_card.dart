import 'package:flutter/material.dart';

import '../foundation/app_theme.dart';
import 'app_card.dart';
import 'app_icon.dart';
import 'app_list_row.dart';

/// Карточка, которая ведёт на другой экран: иконка, название, пояснение
/// и стрелка. Разделы кабинета, история записей.
///
/// Слева не иконка, а аватар: собрать из [AppCard], [AppListRow]
/// и [AppNextArrow].
class AppLinkCard extends StatelessWidget {
  const AppLinkCard({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
    required this.onTap,
    this.selected = false,
  });

  final AppIcons icon;
  final String title;
  final String hint;
  final VoidCallback onTap;

  /// Цветная: требует внимания.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? context.colors.onPrimarySoft
        : context.colors.textSecondary;
    return AppCard(
      selected: selected,
      onTap: onTap,
      child: AppListRow(
        leading: AppIcon(icon, color: color),
        title: title,
        subtitle: hint,
        trailing: AppNextArrow(color: color),
      ),
    );
  }
}

/// Стрелка справа: нажатие откроет другой экран.
class AppNextArrow extends StatelessWidget {
  const AppNextArrow({super.key, this.color});

  /// null: серая, для обычной карточки.
  final Color? color;

  @override
  Widget build(BuildContext context) => AppIcon(
    AppIcons.next,
    size: 20,
    color: color ?? context.colors.textSecondary,
  );
}
