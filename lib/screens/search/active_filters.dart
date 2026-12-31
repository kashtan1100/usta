import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/search.dart';
import '../../ui_kit/ui_kit.dart';

/// Чипы включённых фильтров. Нажатие убирает свой фильтр. «Выезжает ко мне»
/// здесь нет: у него в поиске своя кнопка.
List<AppFilterChip> activeFilters(
  Translations t,
  SearchFilters filters, {
  required void Function(SearchFilters filters) onChanged,
}) {
  final SearchFilters(:trade, :district, :ratingMin, :priceMin, :priceMax) =
      filters;

  AppFilterChip chip(String label, SearchFilters without) =>
      AppFilterChip(label: label, onRemove: () => onChanged(without));

  return [
    if (trade != null)
      chip(t(trade.labelKey), filters.copyWith(trade: () => null)),
    if (district != null)
      chip(district, filters.copyWith(district: () => null)),
    if (ratingMin != null)
      chip(
        t('filters.ratingFrom', {'rating': t.rating(ratingMin)}),
        filters.copyWith(ratingMin: () => null),
      ),
    if (priceMin != null && priceMin > 0)
      chip(
        t('filters.from', {'price': t.shortAmount(priceMin)}),
        filters.copyWith(priceMin: () => null),
      ),
    if (priceMax != null)
      chip(
        t('filters.upTo', {'price': t.shortAmount(priceMax)}),
        filters.copyWith(priceMax: () => null),
      ),
    if (filters.beforeAfter)
      chip(t('filters.beforeAfter'), filters.copyWith(beforeAfter: false)),
    if (filters.freeThisWeek)
      chip(t('filters.freeThisWeek'), filters.copyWith(freeThisWeek: false)),
  ];
}
