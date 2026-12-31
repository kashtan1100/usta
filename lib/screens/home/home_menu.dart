import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Пункты меню. Название берётся из переводов по имени.
/// У открытого раздела иконка залита.
enum HomeMenuItem {
  home(AppIcons.homeOutline, AppIcons.home),
  favorites(AppIcons.heart, AppIcons.heartFilled),
  bookings(AppIcons.calendar, AppIcons.calendarFilled),
  chats(AppIcons.chat, AppIcons.chatFilled),
  profile(AppIcons.profile, AppIcons.profile);

  const HomeMenuItem(this.icon, this.selectedIcon);

  final AppIcons icon;
  final AppIcons selectedIcon;
}

/// Главное меню: внизу на телефоне, слева ([vertical]) на компьютере.
class HomeMenu extends StatelessWidget {
  const HomeMenu({
    super.key,
    required this.current,
    required this.onSelected,
    this.vertical = false,
    this.newBookings = 0,
    this.unread = 0,
  });

  final HomeMenuItem current;
  final ValueChanged<HomeMenuItem> onSelected;
  final bool vertical;

  /// Сколько заявок ждут ответа мастера: число на «Записях».
  final int newBookings;

  /// Сколько непрочитанных сообщений: число на «Чатах».
  final int unread;

  /// Крупнее пять подписей в ряд на телефоне не помещаются.
  static const _maxTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final item in HomeMenuItem.values)
        _MenuItem(
          icon: item == current ? item.selectedIcon : item.icon,
          label: context.t('nav.${item.name}'),
          selected: item == current,
          count: switch (item) {
            HomeMenuItem.bookings => newBookings,
            HomeMenuItem.chats => unread,
            _ => 0,
          },
          onTap: () => onSelected(item),
        ),
    ];

    final menu = Material(
      color: context.colors.surface,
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
                  children: [
                    // Длинному слову больше места: на ширине 320 пяти
                    // одинаковых долей не хватает «Избранному».
                    for (final item in items)
                      Expanded(flex: item.label.length + 3, child: item),
                  ],
                ),
              ),
      ),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxTextScale,
      child: menu,
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.count,
    required this.onTap,
  });

  final AppIcons icon;
  final String label;
  final bool selected;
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
          spacing: 4,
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
