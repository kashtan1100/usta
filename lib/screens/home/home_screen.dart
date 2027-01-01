import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/catalog.dart';
import '../../data/chats.dart';
import '../../data/favorites.dart';
import '../../data/places.dart';
import '../../data/session.dart';
import '../../data/support.dart';
import '../../l10n/translations.dart';
import '../../models/nearby.dart';
import '../../models/search.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/catalog_view.dart';
import '../../widgets/live_bookings.dart';
import '../../widgets/live_data.dart';
import '../../widgets/master_card.dart';
import '../account/account_screen.dart';
import '../bookings/bookings_screen.dart';
import '../chats/chats_screen.dart';
import '../favorites/favorites_screen.dart';
import '../master/master_screen.dart';
import '../profile/profile_screen.dart';
import '../search/search_screen.dart';
import 'home_header.dart';
import 'home_menu.dart';
import 'trade_grid.dart';

/// Главная с меню. Каталог, избранное, записи и чаты меняются на месте, меню
/// остаётся видимым. Пока главная открыта, записи и чаты обновляются: новую
/// заявку и новое сообщение видно из любого раздела.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Открытый раздел. Профиль открывается отдельным экраном.
  HomeMenuItem _tab = HomeMenuItem.home;

  @override
  void initState() {
    super.initState();
    // Не сразу: пока экран строится, сообщать об изменениях нельзя.
    scheduleMicrotask(() {
      catalog.load();
      session.refresh();
      favorites.load();
      places.load();
    });
  }

  void _open(Widget screen) => openScreen(context, screen);

  void _show(HomeMenuItem tab) => setState(() => _tab = tab);

  /// Нажали «Главная»: заодно обновляем мастеров.
  void _showCatalog() {
    _show(HomeMenuItem.home);
    catalog.load();
  }

  /// На другом устройстве могли добавить ещё.
  void _showFavorites() {
    _show(HomeMenuItem.favorites);
    favorites.load();
  }

  @override
  Widget build(BuildContext context) {
    // На компьютере меню слева, на телефоне и планшете внизу.
    final sideMenu = AppLayout.of(context).isDesktop;
    final menu = ListenableBuilder(
      listenable: Listenable.merge([bookings, chats, support, session]),
      builder: (_, _) => _menu(vertical: sideMenu),
    );
    // Разделы остаются в памяти: не теряются прокрутка и открытый чат.
    final content = IndexedStack(
      index: _tabs.indexOf(_tab),
      sizing: StackFit.expand,
      children: [
        _catalog(),
        // Над разделами на компьютере стоит шапка, она учла отступ сверху.
        for (final screen in [
          FavoritesScreen(onFindMaster: () => _show(HomeMenuItem.home)),
          BookingsScreen(onFindMaster: () => _show(HomeMenuItem.home)),
          ChatsScreen(onFindMaster: () => _show(HomeMenuItem.home)),
        ])
          MediaQuery.removePadding(
            context: context,
            removeTop: sideMenu,
            child: screen,
          ),
      ],
    );
    // На компьютере шапка общая, иначе меню прыгало бы вверх и вниз.
    final isHome = _tab == HomeMenuItem.home;
    final showHeader = sideMenu || isHome;

    return PopScope(
      // «Назад» на Android из других разделов возвращает на главную.
      canPop: isHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _show(HomeMenuItem.home);
      },
      child: LiveBookings(
        child: LiveData(
          every: const Duration(seconds: 5),
          load: chats.load,
          child: LiveData(
            every: const Duration(seconds: 10),
            load: support.load,
            child: AnnotatedRegion(
              value: showHeader
                  ? AppSystemBars.header(context)
                  : AppSystemBars.of(context),
              child: Scaffold(
                body: Column(
                  children: [
                    if (showHeader)
                      HomeHeader(
                        onSearch: () =>
                            _open(const SearchScreen(autofocus: true)),
                      ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (sideMenu) menu,
                          // С ключом содержимое переживает смену раскладки.
                          Expanded(
                            key: const ValueKey('content'),
                            child: content,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                bottomNavigationBar: sideMenu ? null : menu,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// В том же порядке, что и в IndexedStack.
  static const _tabs = [
    HomeMenuItem.home,
    HomeMenuItem.favorites,
    HomeMenuItem.bookings,
    HomeMenuItem.chats,
  ];

  Widget _menu({required bool vertical}) => HomeMenu(
    vertical: vertical,
    current: _tab,
    newBookings: bookings.newCount,
    unread: chats.unreadCount + support.unreadCount,
    onSelected: (item) => switch (item) {
      HomeMenuItem.home => _showCatalog(),
      HomeMenuItem.favorites => _showFavorites(),
      HomeMenuItem.bookings || HomeMenuItem.chats => _show(item),
      HomeMenuItem.profile => _open(
        session.isMasterReady ? const ProfileScreen() : const AccountScreen(),
      ),
    },
  );

  Widget _catalog() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: AppContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TradeGrid(
              onSelected: (trade) =>
                  _open(SearchScreen(filters: SearchFilters(trade: trade))),
            ),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: Text(context.t('home.nearby'), style: context.text.title),
            ),
            const SizedBox(height: AppSpacing.lg),
            CatalogView(
              builder: (context, masters) => ListenableBuilder(
                listenable: places,
                builder: (context, _) => AppGrid(
                  minItemWidth: 330,
                  gap: AppSpacing.lg,
                  rowGap: AppSpacing.lg,
                  children: [
                    for (final master in sortNearby(
                      masters,
                      places.current?.point,
                    ))
                      MasterCard(
                        master: master,
                        onTap: () => _open(MasterScreen(master: master)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
