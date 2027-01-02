import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_badges.dart';
import 'app_card.dart';

/// Заголовок карточки и метка состояния справа. На узком месте метка уходит
/// вниз, а не сжимает заголовок.
class AppCardTitle extends StatelessWidget {
  const AppCardTitle(
    this.title, {
    super.key,
    this.label,
    this.tone = AppStatusTone.neutral,
    this.style,
  });

  final String title;

  /// Метка. null: её нет.
  final String? label;
  final AppStatusTone tone;

  /// null: `context.text.name`.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.xxs,
    children: [
      Text(title, style: style ?? context.text.name),
      if (label case final label?) AppStatusLabel(label, tone: tone),
    ],
  );
}

/// Карточка с заголовком, под ним части столбиком: счёт, смета, спор.
class AppTitledCard extends StatelessWidget {
  const AppTitledCard({
    super.key,
    required this.title,
    this.label,
    this.tone = AppStatusTone.neutral,
    required this.children,
  });

  final String title;

  /// Метка состояния справа от заголовка. null: её нет.
  final String? label;
  final AppStatusTone tone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        AppCardTitle(title, label: label, tone: tone),
        ...children,
      ],
    ),
  );
}
