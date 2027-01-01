import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Один вариант из нескольких: название, пояснение и кружок справа.
/// Без [onTap] его только видно, кружка нет.
///
/// Вариантов мало и они крупные (роль, язык): взять `AppOptionCard`.
class AppOptionRow extends StatelessWidget {
  const AppOptionRow({
    super.key,
    required this.title,
    this.subtitle,
    this.selected = false,
    this.busy = false,
    this.inCard = true,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool selected;

  /// Занято, выбрать нельзя: красный, как занятый день в календаре.
  final bool busy;

  /// Ряд лежит на карточке. false: прямо на фоне, в нижнем листе.
  final bool inCard;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subtitle = this.subtitle;
    final ink = busy ? colors.onBusy : colors.ink;
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: Material(
        color: busy
            ? colors.busy
            : selected
            ? colors.primarySoft
            : inCard
            ? colors.background
            : colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: BorderSide(
            width: 2,
            color: selected ? colors.primary : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.control),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: context.text.label.copyWith(color: ink),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: context.text.caption.copyWith(
                            color: busy || selected ? ink : null,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onTap != null) _mark(colors),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Кружок справа: видно, что вариант выбирают, и какой выбран.
  Widget _mark(AppColors colors) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: selected ? colors.primary : colors.surface,
      border: Border.all(
        width: 2,
        color: selected ? colors.primary : colors.switchOff,
      ),
      shape: BoxShape.circle,
    ),
    child: selected
        ? AppIcon(AppIcons.check, size: 14, color: colors.onPrimary)
        : null,
  );
}
