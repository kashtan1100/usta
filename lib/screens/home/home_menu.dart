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
        AppMenuItem(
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
                  vertical: AppSpacing.xxl,
                ),
                child: Column(spacing: AppSpacing.section, children: items),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.md,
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
