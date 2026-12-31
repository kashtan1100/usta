import 'package:flutter/material.dart';

import '../../data/places.dart';
import '../../data/test_data.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/search.dart';
import '../../models/trade.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/comes_to_me.dart';

/// Фильтры поиска. Кнопка «Показать» закрывает экран и возвращает
/// выбранные [SearchFilters], «Назад» оставляет прежние.
class FiltersScreen extends StatefulWidget {
  const FiltersScreen({super.key, required this.initial, required this.count});

  final SearchFilters initial;

  /// Сколько найдётся с такими фильтрами.
  final int Function(SearchFilters filters) count;

  @override
  State<FiltersScreen> createState() => _FiltersScreenState();
}

class _FiltersScreenState extends State<FiltersScreen> {
  /// Видны сразу, остальные профессии под «Ещё».
  static const _mainTrades = [Trade.plumber, Trade.tiling, Trade.finishing];
  static const _ratings = [4.0, 4.5];

  late SearchFilters _filters = widget.initial;
  late bool _allTrades =
      _filters.trade != null && !_mainTrades.contains(_filters.trade);

  void _set(SearchFilters filters) => setState(() => _filters = filters);

  Future<void> _setComesToMe(bool value) async {
    if (value && !await askPlaceWithPoint(context)) return;
    if (mounted) _set(_filters.copyWith(comesToMe: value));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final place = places.current;
    final hasPoint = place?.point != null;
    final trades = {..._mainTrades, if (_allTrades) ...Trade.values};

    return AppPage(
      title: t('filters.title'),
      bottom: Row(
        spacing: AppSpacing.md,
        children: [
          Expanded(
            child: AppButton(
              label: t('filters.reset'),
              kind: AppButtonKind.secondary,
              onPressed: () => _set(const SearchFilters()),
            ),
          ),
          Expanded(
            child: AppButton(
              label: t('filters.show', {'count': widget.count(_filters)}),
              onPressed: () => Navigator.of(context).pop(_filters),
            ),
          ),
        ],
      ),
      children: [
        _chips(t('field.trade'), [
          _tradeChip(t('filters.anyTrade'), null),
          for (final trade in trades) _tradeChip(t(trade.labelKey), trade),
          if (!_allTrades)
            AppChip(
              label: t('common.more'),
              selected: false,
              onTap: () => setState(() => _allTrades = true),
            ),
        ]),
        _chips(t('field.district'), [
          for (final district in testDistricts)
            _districtChip(district, district),
          _districtChip(t('filters.allDistricts'), null),
        ]),
        AppSection(
          title: t('field.priceFrom'),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              Expanded(
                child: AppAmountField(
                  label: t('filters.min'),
                  hint: t.number(0),
                  value: _filters.priceMin,
                  onChanged: (value) =>
                      _set(_filters.copyWith(priceMin: () => value)),
                ),
              ),
              Expanded(
                child: AppAmountField(
                  label: t('filters.max'),
                  value: _filters.priceMax,
                  onChanged: (value) =>
                      _set(_filters.copyWith(priceMax: () => value)),
                ),
              ),
            ],
          ),
        ),
        _chips(t('filters.rating'), [
          _ratingChip(t('filters.anyRating'), null),
          for (final rating in _ratings)
            _ratingChip(
              t('filters.ratingFrom', {'rating': t.rating(rating)}),
              rating,
            ),
        ]),
        Column(
          spacing: AppSpacing.sm,
          children: [
            AppSwitchRow(
              label: t('filters.comesToMe'),
              hint: hasPoint
                  ? t('filters.comesToMeHint', {'place': place!.label})
                  : t('filters.comesToMeNoPlace'),
              value: _filters.comesToMe && hasPoint,
              onChanged: _setComesToMe,
            ),
            AppSwitchRow(
              label: t('filters.beforeAfter'),
              value: _filters.beforeAfter,
              onChanged: (value) => _set(_filters.copyWith(beforeAfter: value)),
            ),
            AppSwitchRow(
              label: t('filters.freeThisWeek'),
              value: _filters.freeThisWeek,
              onChanged: (value) =>
                  _set(_filters.copyWith(freeThisWeek: value)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _chips(String title, List<Widget> chips) => AppSection(
    title: title,
    child: Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: chips,
    ),
  );

  Widget _tradeChip(String label, Trade? trade) => AppChip(
    label: label,
    selected: trade == _filters.trade,
    onTap: () => _set(_filters.copyWith(trade: () => trade)),
  );

  Widget _districtChip(String label, String? district) => AppChip(
    label: label,
    selected: district == _filters.district,
    onTap: () => _set(_filters.copyWith(district: () => district)),
  );

  Widget _ratingChip(String label, double? rating) => AppChip(
    label: label,
    selected: rating == _filters.ratingMin,
    onTap: () => _set(_filters.copyWith(ratingMin: () => rating)),
  );
}
