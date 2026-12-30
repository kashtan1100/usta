import 'master.dart';
import 'trade.dart';
import 'work.dart';

/// Выбранные фильтры поиска. null значит «не важно».
class SearchFilters {
  const SearchFilters({
    this.trade,
    this.district,
    this.priceMin,
    this.priceMax,
    this.ratingMin,
    this.beforeAfter = false,
    this.freeThisWeek = false,
  });

  final Trade? trade;
  final String? district;
  final int? priceMin;
  final int? priceMax;
  final double? ratingMin;

  /// Только работы с фото до и после.
  final bool beforeAfter;
  final bool freeThisWeek;

  /// Поля, где бывает null, передаются функцией: `trade: () => null`.
  SearchFilters copyWith({
    Trade? Function()? trade,
    String? Function()? district,
    int? Function()? priceMin,
    int? Function()? priceMax,
    double? Function()? ratingMin,
    bool? beforeAfter,
    bool? freeThisWeek,
  }) => SearchFilters(
    trade: trade == null ? this.trade : trade(),
    district: district == null ? this.district : district(),
    priceMin: priceMin == null ? this.priceMin : priceMin(),
    priceMax: priceMax == null ? this.priceMax : priceMax(),
    ratingMin: ratingMin == null ? this.ratingMin : ratingMin(),
    beforeAfter: beforeAfter ?? this.beforeAfter,
    freeThisWeek: freeThisWeek ?? this.freeThisWeek,
  );

  bool _allowsMaster(Master master) =>
      (trade == null || master.trades.contains(trade)) &&
      (district == null || master.worksIn(district!)) &&
      (ratingMin == null || (master.rating ?? 0) >= ratingMin!) &&
      (!freeThisWeek || master.freeThisWeek);

  bool _allowsPrice(int price) =>
      price >= (priceMin ?? 0) && (priceMax == null || price <= priceMax!);
}

/// Найденный мастер. [similarWorks]: работы, подходящие под запрос.
/// null, если нашли по самому мастеру (профессия, имя, район).
typedef FoundMaster = ({Master master, List<Work>? similarWorks});
typedef FoundWork = ({Master master, Work work});

class SearchResults {
  const SearchResults._(this.masters, this.works);

  /// Цену сравниваем с тем, что видно на карточке: у мастера это «цена от»,
  /// у работы её стоимость.
  ///
  /// [tradeLabel]: название профессии на языке интерфейса.
  factory SearchResults.find(
    List<Master> source, {
    required String query,
    required SearchFilters filters,
    required String Function(Trade trade) tradeLabel,
  }) {
    final masters = <FoundMaster>[];
    final works = <FoundWork>[];

    for (final master in source.where(filters._allowsMaster)) {
      final labels = master.trades.map(tradeLabel).toList();
      final byMaster = master.matches(query, labels);
      final found = [
        for (final work in master.works)
          if ((!filters.beforeAfter || work.before != null) &&
              master.matches(query, labels, work: work))
            work,
      ];

      if (filters._allowsPrice(master.priceFrom) &&
          (found.isNotEmpty || (byMaster && !filters.beforeAfter))) {
        masters.add((master: master, similarWorks: byMaster ? null : found));
      }
      for (final work in found) {
        if (filters._allowsPrice(work.price)) {
          works.add((master: master, work: work));
        }
      }
    }
    return SearchResults._(masters, works);
  }

  final List<FoundMaster> masters;
  final List<FoundWork> works;
}
