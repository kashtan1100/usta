import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/catalog.dart';
import '../../data/session.dart';
import '../../data/test_data.dart';
import '../../l10n/translations.dart';
import '../../models/search.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_card.dart';
import '../master/master_screen.dart';
import '../profile/profile_screen.dart';
import '../role/role_screen.dart';
import '../search/search_screen.dart';
import 'home_header.dart';
import 'home_menu.dart';
import 'trade_grid.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));

    final list = SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: AppContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TradeGrid(
              onSelected: (trade) =>
                  open(SearchScreen(filters: SearchFilters(trade: trade))),
            ),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: Text(context.t('home.nearby'), style: AppText.title),
            ),
            const SizedBox(height: AppSpacing.lg),
            // Мастер выложил работу или поменял профиль: каталог обновляется.
            ListenableBuilder(
              listenable: session,
              builder: (context, _) => AppGrid(
                minItemWidth: 330,
                gap: AppSpacing.lg,
                rowGap: AppSpacing.lg,
                children: [
                  for (final master in catalogMasters)
                    MasterCard(
                      master: master,
                      onTap: () => open(MasterScreen(master: master)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    // На компьютере меню слева, на телефоне и планшете внизу.
    final sideMenu = AppLayout.of(context).isDesktop;
    final menu = HomeMenu(
      vertical: sideMenu,
      onProfile: () => open(
        session.isMasterReady ? const ProfileScreen() : const RoleScreen(),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            HomeHeader(
              city: testCity,
              onSearch: () => open(const SearchScreen(autofocus: true)),
            ),
            Expanded(
              child: sideMenu
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        menu,
                        Expanded(child: list),
                      ],
                    )
                  : list,
            ),
          ],
        ),
        bottomNavigationBar: sideMenu ? null : menu,
      ),
    );
  }
}
