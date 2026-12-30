import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/test_data.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../master/master_screen.dart';
import 'bottom_menu.dart';
import 'home_header.dart';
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            HomeHeader(city: testCity, searchController: _search),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: _search,
                builder: (context, value, _) => _buildList(value.text.trim()),
              ),
            ),
          ],
        ),
        bottomNavigationBar: const BottomMenu(),
      ),
    );
  }

  Widget _buildList(String query) {
    final t = context.t;
    final masters = testMasters
        .where((master) => master.matches(query, t(master.trade.labelKey)))
        .toList();

    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.xl,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
        for (final master in masters)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.lg),
            child: MasterCard(master: master, onTap: () => _openMaster(master)),
          ),
      ],
    );
  }
}
