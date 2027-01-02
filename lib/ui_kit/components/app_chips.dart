import 'dart:ui';

import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Чип выбора: фильтр, день, профессия.
/// Выбор из списка: [AppChoiceChips]. Чипы вразнобой: [AppChipRow] или `Wrap`.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.muted = false,
    this.busy = false,
    this.icon,
  });

  final String label;
  final bool selected;

  /// null: выбрать нельзя.
  final VoidCallback? onTap;

  /// Цвет фона экрана вместо белого: на белой карточке.
  final bool muted;

  /// Занято: чип красный, со словом «Занято», и выбрать его нельзя.
  final bool busy;

  /// Иконка перед подписью.
  final AppIcons? icon;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final label = busy
        ? '${this.label} · ${context.t('common.busy')}'
        : this.label;
    final onTap = busy ? null : this.onTap;
    final foreground = selected ? context.colors.onInverse : context.colors.ink;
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
          foreground: foreground,
          busy: busy,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: icon == null
            ? Text(label)
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,
                children: [
                  AppIcon(
                    icon,
                    size: 20,
                    color: onTap == null
                        ? context.colors.textSecondary
                        : foreground,
                  ),
                  Flexible(child: Text(label)),
                ],
              ),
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

/// Выбор из списка чипами. Не поместились: переходят на новую строку.
/// Один или несколько сразу, решает [isSelected].
class AppChoiceChips<T> extends StatelessWidget {
  const AppChoiceChips({
    super.key,
    required this.values,
    required this.labelOf,
    required this.isSelected,
    required this.onTap,
    this.muted = false,
  });

  final Iterable<T> values;
  final String Function(T value) labelOf;
  final bool Function(T value) isSelected;
  final ValueChanged<T> onTap;

  /// Цвет фона экрана вместо белого: на белой карточке.
  final bool muted;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: [
      for (final value in values)
        AppChip(
          label: labelOf(value),
          selected: isSelected(value),
          onTap: () => onTap(value),
          muted: muted,
        ),
    ],
  );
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

/// Общий вид всех чипов.
ButtonStyle _chipStyle(
  BuildContext context, {
  required Color background,
  required Color foreground,
  required EdgeInsets padding,
  bool busy = false,
}) => FilledButton.styleFrom(
  backgroundColor: background,
  foregroundColor: foreground,
  disabledBackgroundColor: busy ? context.colors.busy : context.colors.track,
  disabledForegroundColor: busy
      ? context.colors.onBusy
      : context.colors.textSecondary,
  minimumSize: const Size(0, AppSizes.touch),
  padding: padding,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  shape: const StadiumBorder(),
  textStyle: context.text.captionStrong,
);
