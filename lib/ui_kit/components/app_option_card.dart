import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Крупный вариант выбора: «Я клиент» или «Я мастер». Слева иконка [icon]
/// или две буквы [mark], как у языков.
class AppOptionCard extends StatelessWidget {
  const AppOptionCard({
    super.key,
    this.icon,
    this.mark,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
    this.accent = false,
  }) : assert((icon == null) != (mark == null));

  final AppIcons? icon;
  final String? mark;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  /// Иконка на медовом фоне, а не на бирюзовом.
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final markColor = accent
        ? context.colors.onAccent
        : context.colors.onPrimarySoft;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: context.colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            width: 2,
            color: selected ? context.colors.primary : context.colors.surface,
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
                    color: accent
                        ? context.colors.accent
                        : context.colors.primarySoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: icon == null
                      // Название рядом говорит то же самое.
                      ? ExcludeSemantics(
                          child: Text(
                            mark!,
                            style: context.text.stat.copyWith(color: markColor),
                            textScaler: TextScaler.noScaling,
                          ),
                        )
                      : AppIcon(icon!, size: 28, color: markColor),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.text.stat),
                      if (subtitle case final subtitle?)
                        Text(subtitle, style: context.text.caption),
                    ],
                  ),
                ),
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? context.colors.primary
                        : context.colors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? AppIcon(
                          AppIcons.check,
                          size: 18,
                          color: context.colors.onPrimary,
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
