import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/catalog.dart';
import '../../data/session.dart';
import '../../data/test_data.dart';
import '../../l10n/translations.dart';
import '../../models/search.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/catalog_view.dart';
import '../../widgets/master_card.dart';
import '../account/account_screen.dart';
import '../chats/chats_screen.dart';
import '../master/master_screen.dart';
import '../profile/profile_screen.dart';
import '../search/search_screen.dart';
import 'home_header.dart';
import 'home_menu.dart';
import 'trade_grid.dart';

/// Главная с меню. Каталог и чаты меняются на месте, меню остаётся видимым.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isChats = false;

  @override
  void initState() {
    super.initState();
    // Не сразу: пока экран строится, сообщать об изменениях нельзя.
    scheduleMicrotask(() {
      catalog.load();
      session.refresh();
    });
  }

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  void _showChats(bool value) => setState(() => _isChats = value);

  /// Нажали «Главная»: заодно обновляем мастеров.
  void _showCatalog() {
    _showChats(false);
    catalog.load();
  }

  @override
  Widget build(BuildContext context) {
    // На компьютере меню слева, на телефоне и планшете внизу.
    final sideMenu = AppLayout.of(context).isDesktop;
    final menu = HomeMenu(
      vertical: sideMenu,
      current: _isChats ? HomeMenuItem.chats : HomeMenuItem.home,
      onSelected: (item) => switch (item) {
        HomeMenuItem.home => _showCatalog(),
        HomeMenuItem.chats => _showChats(true),
        HomeMenuItem.profile => _open(
          session.isMasterReady ? const ProfileScreen() : const AccountScreen(),
        ),
        HomeMenuItem.favorites => null,
      },
    );
    // Обе части остаются в памяти: не теряются прокрутка и открытый чат.
    final content = IndexedStack(
      index: _isChats ? 1 : 0,
      sizing: StackFit.expand,
      children: [
        _catalog(),
        // Над чатами на компьютере стоит шапка, она уже учла отступ сверху.
        MediaQuery.removePadding(
          context: context,
          removeTop: sideMenu,
          child: ChatsScreen(onFindMaster: () => _showChats(false)),
        ),
      ],
    );
    // На компьютере шапка общая, иначе меню прыгало бы вверх и вниз.
    final showHeader = sideMenu || !_isChats;

    return PopScope(
      // «Назад» на Android из чатов возвращает на главную.
      canPop: !_isChats,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _showChats(false);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: showHeader
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: Scaffold(
          body: Column(
            children: [
              if (showHeader)
                HomeHeader(
                  city: testCity,
                  onSearch: () => _open(const SearchScreen(autofocus: true)),
                ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (sideMenu) menu,
                    // С ключом содержимое переживает смену раскладки.
                    Expanded(key: const ValueKey('content'), child: content),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: sideMenu ? null : menu,
        ),
      ),
    );
  }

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
              child: Text(context.t('home.nearby'), style: AppText.title),
            ),
            const SizedBox(height: AppSpacing.lg),
            CatalogView(
              builder: (context, masters) => AppGrid(
                minItemWidth: 330,
                gap: AppSpacing.lg,
                rowGap: AppSpacing.lg,
                children: [
                  for (final master in masters)
                    MasterCard(
                      master: master,
                      onTap: () => _open(MasterScreen(master: master)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
