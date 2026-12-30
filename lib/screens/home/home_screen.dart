import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/test_data.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../master/master_screen.dart';
import 'home_header.dart';
import 'home_menu.dart';
import 'master_card.dart';
import 'trade_grid.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openMaster(Master master) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MasterScreen(master: master)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = ValueListenableBuilder(
      valueListenable: _search,
      builder: (context, value, _) => _buildList(value.text.trim()),
    );
    // На компьютере меню слева, на телефоне и планшете внизу.
    final sideMenu = AppLayout.of(context).isDesktop;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            HomeHeader(city: testCity, searchController: _search),
            Expanded(
              child: sideMenu
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const HomeMenu(vertical: true),
                        Expanded(child: list),
                      ],
                    )
                  : list,
            ),
          ],
        ),
        bottomNavigationBar: sideMenu ? null : const HomeMenu(),
      ),
    );
  }

  Widget _buildList(String query) {
    final t = context.t;
    final masters = testMasters
        .where((master) => master.matches(query, t(master.trade.labelKey)))
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: AppContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TradeGrid(
              query: query,
              // Профессия подставляется в поиск, «Все» его очищает.
              onSelected: (trade) =>
                  _search.text = trade == null ? '' : t(trade.labelKey),
            ),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: Text(
                query.isEmpty
                    ? t('home.nearby')
                    : t('search.masters', {'count': masters.length}),
                style: AppText.title,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppGrid(
              minItemWidth: 330,
              gap: AppSpacing.lg,
              rowGap: AppSpacing.lg,
              children: [
                for (final master in masters)
                  MasterCard(master: master, onTap: () => _openMaster(master)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
