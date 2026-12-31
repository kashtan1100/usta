import 'package:flutter/material.dart';

import '../../data/catalog.dart';
import '../../data/places.dart';
import '../../l10n/translations.dart';
import '../../models/nearby.dart';
import '../../models/search.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/catalog_view.dart';
import '../../widgets/comes_to_me.dart';
import '../../widgets/master_card.dart';
import '../../widgets/work_card.dart';
import '../filters/filters_screen.dart';
import '../master/master_screen.dart';
import '../work/work_screen.dart';
import 'active_filters.dart';
import 'masters_map.dart';

/// Поиск мастеров и работ. Результаты меняются сразу, пока печатают.
/// Сначала те, кто ближе к выбранному месту и с рейтингом выше.
///
/// Мастеров можно показать на карте. На компьютере список остаётся слева.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    this.filters = const SearchFilters(),
    this.autofocus = false,
  });

  /// Фильтры, с которыми открыть экран.
  final SearchFilters filters;

  /// Сразу поставить курсор в поле.
  final bool autofocus;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _query = TextEditingController();
  late SearchFilters _filters = widget.filters;

  /// 0 мастера, 1 работы.
  int _tab = 0;

  /// Мастера на карте вместо списка.
  bool _onMap = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  SearchResults _find(SearchFilters filters) => SearchResults.find(
    sortNearby(catalogMasters, places.current?.point),
    query: _query.text,
    filters: filters,
    tradeLabel: (trade) => context.t(trade.labelKey),
    place: places.current?.point,
  );

  Future<T?> _open<T>(Widget screen) {
    FocusManager.instance.primaryFocus?.unfocus();
    return Navigator.of(context)
        .push(MaterialPageRoute<T>(builder: (_) => screen));
  }

  Future<void> _openFilters() async {
    final filters = await _open<SearchFilters>(
      FiltersScreen(
        initial: _filters,
        // Считаем то, что на открытой вкладке.
        count: (filters) {
          final results = _find(filters);
          return _tab == 0 ? results.masters.length : results.works.length;
        },
      ),
    );
    if (filters != null && mounted) setState(() => _filters = filters);
  }

  Future<void> _toggleComesToMe() async {
    final isOn = _filters.comesToMe && places.current?.point != null;
    if (!isOn && !await askPlaceWithPoint(context)) return;
    if (mounted) {
      setState(() => _filters = _filters.copyWith(comesToMe: !isOn));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final filterChips = activeFilters(
      t,
      _filters,
      onChanged: (filters) => setState(() => _filters = filters),
    );

    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
                bottom: AppSpacing.lg,
              ),
              child: AppContent(
                child: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    const AppBackButton(),
                    Expanded(
                      child: AppSearchField(
                        controller: _query,
                        hint: t('home.searchPlaceholder'),
                        compact: true,
                        autofocus: widget.autofocus,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    AppIconButton(
                      icon: AppIcons.filters,
                      label: t('filters.title'),
                      onPressed: _openFilters,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _tab == 0 && _onMap && catalog.masters != null
                  ? _map(filterChips)
                  : SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(
                        top: AppSpacing.xxs,
                        bottom: 24,
                      ),
                      child: AppContent(
                        child: CatalogView(
                          builder: (context, _) =>
                              _results(_find(_filters), filterChips),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _results(SearchResults results, List<Widget> filterChips) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.page,
      children: [
        // На большом экране вкладки не растягиваются.
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppWidth.form),
            child: AppSegmented(
              labels: [
                t('search.masters', {'count': results.masters.length}),
                t('search.works', {'count': results.works.length}),
              ],
              selected: _tab,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
          ),
        ),
        _chips(filterChips),
        _tab == 0 ? _masters(results.masters) : _works(results.works),
      ],
    );
  }

  Widget _chips(List<Widget> filterChips) => AppChipRow(
    children: [
      if (_tab == 0)
        AppChip(
          label: context.t('search.onMap'),
          selected: _onMap,
          onTap: () => setState(() => _onMap = !_onMap),
        ),
      AppChip(
        label: context.t('filters.comesToMe'),
        selected: _filters.comesToMe && places.current?.point != null,
        onTap: _toggleComesToMe,
      ),
      ...filterChips,
    ],
  );

  /// Карта занимает всё, что осталось. Вкладок здесь нет: на телефоне
  /// на боку для них нет места.
  Widget _map(List<Widget> filterChips) {
    final found = _find(_filters).masters;
    final map = MastersMap(
      // Нашлись другие мастера: показать сразу всех.
      key: ValueKey(found.map((item) => item.master.id).join(',')),
      masters: [for (final item in found) item.master],
      onOpen: (master) => _open<void>(MasterScreen(master: master)),
    );
    return Column(
      spacing: AppSpacing.lg,
      children: [
        AppContent(child: _chips(filterChips)),
        Expanded(
          child: AppLayout.of(context).isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 420,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          0,
                          AppSpacing.page,
                          24,
                        ),
                        child: _masters(found),
                      ),
                    ),
                    Expanded(child: map),
                  ],
                )
              : map,
        ),
      ],
    );
  }

  Widget _masters(List<FoundMaster> masters) {
    if (masters.isEmpty) return const _Empty();
    return AppGrid(
      minItemWidth: 330,
      gap: AppSpacing.page,
      rowGap: AppSpacing.page,
      children: [
        for (final (:master, :similarWorks) in masters)
          MasterCard(
            master: master,
            similarWorks: similarWorks,
            onTap: () => _open<void>(MasterScreen(master: master)),
          ),
      ],
    );
  }

  Widget _works(List<FoundWork> works) {
    if (works.isEmpty) return const _Empty();
    return AppGrid(
      minItemWidth: 160,
      minColumns: 2,
      rowGap: AppSpacing.xl,
      children: [
        for (final (:master, :work) in works)
          WorkCard(
            work: work,
            onTap: () => _open<void>(WorkScreen(master: master, work: work)),
          ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => AppEmpty(
    icon: AppIcons.search,
    title: context.t('search.empty'),
    hint: context.t('search.emptyHint'),
  );
}
