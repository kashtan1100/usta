import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Главное меню: внизу на телефоне, слева ([vertical]) на компьютере.
class HomeMenu extends StatelessWidget {
  const HomeMenu({super.key, required this.onProfile, this.vertical = false});

  final VoidCallback onProfile;
  final bool vertical;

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
          // TODO: чаты (Chats.html) и избранное (макета нет),
          // пока не нажимаются.
          onTap: key == 'profile' ? onProfile : null,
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
    required this.onTap,
  });

  final AppIcons icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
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
      ),
    );
  }
}
