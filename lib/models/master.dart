import 'review.dart';
import 'trade.dart';
import 'work.dart';

class Master {
  const Master({
    required this.id,
    required this.name,
    required this.trade,
    required this.rating,
    required this.district,
    required this.priceFrom,
    required this.experienceYears,
    required this.reviewsCount,
    required this.about,
    required this.cover,
    required this.collections,
    required this.works,
    required this.reviews,
    this.searchWords = const [],
  });

  final int id;
  final String name;
  final Trade trade;
  final double rating;
  final String district;
  final int priceFrom;
  final int experienceYears;
  final int reviewsCount;
  final String about;
  final String cover;
  final List<WorkCollection> collections;

  /// Сначала новые.
  final List<Work> works;
  final List<Review> reviews;

  /// Другие названия профессии, по которым мастера тоже надо находить.
  final List<String> searchWords;

  int get worksCount =>
      collections.fold(0, (sum, collection) => sum + collection.worksCount);

  /// [tradeLabel]: название профессии на языке интерфейса.
  bool matches(String query, String tradeLabel) {
    final text = query.trim().toLowerCase();
    return [
      tradeLabel,
      ...searchWords,
    ].any((word) => word.toLowerCase().contains(text));
  }
}
