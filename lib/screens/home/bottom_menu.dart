import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

class BottomMenu extends StatelessWidget {
  const BottomMenu({super.key});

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
    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          child: Row(
            children: [
              for (final MapEntry(:key, value: icon) in _items.entries)
                Expanded(child: _item(context, key, icon)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, String key, AppIcons icon) {
    final selected = key == _current;
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Semantics(
      selected: selected,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          AppIcon(icon, size: 26, color: color),
          Text(
            context.t('nav.$key'),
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
