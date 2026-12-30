import 'master_form.dart';
import 'review.dart';
import 'text_search.dart';
import 'trade.dart';
import 'work.dart';

class Master {
  const Master({
    required this.id,
    required this.name,
    required this.trades,
    required this.rating,
    required this.district,
    required this.priceFrom,
    required this.reviewsCount,
    required this.about,
    required this.cover,
    required this.collections,
    required this.works,
    required this.reviews,
    this.searchWords = const [],
    this.freeThisWeek = false,
    this.online = false,
    this.experienceYears,
    this.experience,
  });

  final int id;
  final String name;

  /// Пусто, если профессии нет в списке («Другое»).
  final List<Trade> trades;

  /// null, пока никто не оценил.
  final double? rating;

  /// Один район или несколько через запятую: «Чиланзар, Юнусабад».
  final String district;
  final int priceFrom;
  final int reviewsCount;
  final String about;
  final String cover;
  final List<WorkCollection> collections;

  /// Сначала новые.
  final List<Work> works;
  final List<Review> reviews;

  /// Другие названия профессии, по которым мастера тоже надо находить.
  final List<String> searchWords;
  final bool freeThisWeek;

  /// Сейчас в сети.
  final bool online;

  /// Опыт: точное число лет или вариант из анкеты.
  final int? experienceYears;
  final Experience? experience;

  int get worksCount =>
      collections.fold(0, (sum, collection) => sum + collection.worksCount);

  /// Мастер вместе с отзывами [added], они встают первыми.
  ///
  /// Рейтинг это среднее всех оценок: прежние [reviewsCount] штук со средним
  /// [rating] и новые. Без новых отзывов ничего не меняется.
  Master withReviews(List<Review> added) {
    if (added.isEmpty) return this;
    final count = reviewsCount + added.length;
    final sum = added.fold(
      (rating ?? 0) * reviewsCount,
      (sum, review) => sum + review.stars,
    );
    return Master(
      id: id,
      name: name,
      trades: trades,
      rating: sum / count,
      district: district,
      priceFrom: priceFrom,
      reviewsCount: count,
      about: about,
      cover: cover,
      collections: collections,
      works: works,
      reviews: [...added, ...reviews],
      searchWords: searchWords,
      freeThisWeek: freeThisWeek,
      online: online,
      experienceYears: experienceYears,
      experience: experience,
    );
  }

  bool worksIn(String district) => this.district
      .split(',')
      .any((own) => own.trim().toLowerCase() == district.toLowerCase());

  /// Подходит ли мастер под запрос, а с [work] ещё и под слова из этой работы.
  ///
  /// [tradeLabels]: названия профессий на языке интерфейса.
  bool matches(String query, Iterable<String> tradeLabels, {Work? work}) =>
      matchesWords(query, [
        ...tradeLabels,
        ...searchWords,
        name,
        district,
        if (work != null) ...[work.title, work.category],
      ]);
}
