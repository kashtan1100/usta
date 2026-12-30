import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/catalog.dart';
import '../../l10n/translations.dart';
import '../../models/search.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_card.dart';
import '../../widgets/work_card.dart';
import '../filters/filters_screen.dart';
import '../master/master_screen.dart';
import '../work/work_screen.dart';
import 'active_filters.dart';

/// Поиск мастеров и работ. Результаты меняются сразу, пока печатают.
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

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  SearchResults _find(SearchFilters filters) => SearchResults.find(
    catalogMasters,
    query: _query.text,
    filters: filters,
    tradeLabel: (trade) => context.t(trade.labelKey),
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

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final results = _find(_filters);
    final filterChips = activeFilters(
      t,
      _filters,
      onChanged: (filters) => setState(() => _filters = filters),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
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
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(top: AppSpacing.xxs, bottom: 24),
                child: AppContent(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.page,
                    children: [
                      // На большом экране вкладки не растягиваются.
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: AppWidth.form,
                          ),
                          child: AppSegmented(
                            labels: [
                              t('search.masters', {
                                'count': results.masters.length,
                              }),
                              t('search.works', {
                                'count': results.works.length,
                              }),
                            ],
                            selected: _tab,
                            onChanged: (tab) => setState(() => _tab = tab),
                          ),
                        ),
                      ),
                      if (filterChips.isNotEmpty)
                        AppChipRow(children: filterChips),
                      _tab == 0
                          ? _masters(results.masters)
                          : _works(results.works),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        spacing: AppSpacing.sm,
        children: [
          const AppIcon(
            AppIcons.search,
            size: 42,
            color: AppColors.textSecondary,
          ),
          Text(
            context.t('search.empty'),
            style: AppText.section,
            textAlign: TextAlign.center,
          ),
          Text(
            context.t('search.emptyHint'),
            style: AppText.body.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
