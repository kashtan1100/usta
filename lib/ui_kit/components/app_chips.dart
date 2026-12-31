import 'dart:ui';

import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Чип выбора: фильтр, день, профессия.
/// Несколько чипов класть в [AppChipRow] или в `Wrap`.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.muted = false,
  });

  final String label;
  final bool selected;

  /// null: выбрать нельзя.
  final VoidCallback? onTap;

  /// Цвет фона экрана вместо белого: на белой карточке.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: FilledButton(
        onPressed: onTap,
        style: _chipStyle(
          context,
          background: selected
              ? context.colors.inverse
              : muted
              ? context.colors.background
              : context.colors.surface,
          foreground: selected ? context.colors.onInverse : context.colors.ink,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Text(label),
      ),
    );
  }
}

/// Включённый фильтр с крестиком. Нажатие убирает фильтр.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({super.key, required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onRemove,
      style: _chipStyle(
        context,
        background: context.colors.primarySoft,
        foreground: context.colors.onPrimarySoft,
        padding: const EdgeInsets.only(left: 14, right: 10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.xs,
        children: [
          Flexible(
            child: Text(
              label,
              semanticsLabel: context.t('search.removeFilter', {'name': label}),
            ),
          ),
          AppIcon(
            AppIcons.close,
            size: 18,
            color: context.colors.onPrimarySoft,
          ),
        ],
      ),
    );
  }
}

/// Чипы в одну строку. Если не помещаются, строка прокручивается.
class AppChipRow extends StatelessWidget {
  const AppChipRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      // Чтобы на компьютере строку можно было тянуть мышью.
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: PointerDeviceKind.values.toSet(),
        scrollbars: false,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(spacing: AppSpacing.sm, children: children),
      ),
    );
  }
}

ButtonStyle _chipStyle(
  BuildContext context, {
  required Color background,
  required Color foreground,
  required EdgeInsets padding,
}) => FilledButton.styleFrom(
  backgroundColor: background,
  foregroundColor: foreground,
  disabledBackgroundColor: context.colors.track,
  disabledForegroundColor: context.colors.textSecondary,
  minimumSize: const Size(0, AppSizes.touch),
  padding: padding,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  shape: const StadiumBorder(),
  textStyle: context.text.captionStrong,
);
