import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Главное меню: внизу на телефоне, слева ([vertical]) на компьютере.
class HomeMenu extends StatelessWidget {
  const HomeMenu({super.key, this.vertical = false});

  final bool vertical;

  // Пока готова только главная, остальные разделы не нажимаются.
  static const _current = 'home';
  static const _items = {
    'home': AppIcons.home,
    'favorites': AppIcons.heart,
    'chats': AppIcons.chat,
    'profile': AppIcons.profile,
  };

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final MapEntry(:key, value: icon) in _items.entries)
        _MenuItem(
          icon: icon,
          label: context.t('nav.$key'),
          selected: key == _current,
        ),
    ];

    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        right: !vertical,
        child: vertical
            ? SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: 24,
                ),
                child: Column(spacing: 28, children: items),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                child: Row(
                  children: [for (final item in items) Expanded(child: item)],
                ),
              ),
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final AppIcons icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Semantics(
      selected: selected,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          AppIcon(icon, size: 26, color: color),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.tiny.copyWith(
              color: color,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
