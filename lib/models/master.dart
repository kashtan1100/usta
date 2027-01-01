import 'package:latlong2/latlong.dart';

import 'avatar.dart';
import 'master_form.dart';
import 'rating.dart';
import 'review.dart';
import 'text_search.dart';
import 'trade.dart';
import 'travel_zone.dart';
import 'work.dart';

/// Мастер из каталога.
class Master {
  const Master({
    required this.id,
    required this.name,
    this.avatar,
    required this.trades,
    required this.rating,
    required this.district,
    required this.priceFrom,
    this.hourPrice,
    required this.reviewsCount,
    required this.about,
    required this.cover,
    required this.collections,
    required this.works,
    required this.reviews,
    this.stats = const MasterStats(),
    this.searchWords = const [],
    this.freeThisWeek = false,
    this.online = false,
    this.experienceYears,
    this.experience,
    this.point,
    this.zone = const TravelZone(),
    this.isPaused = false,
    this.acceptsOf10,
    this.listGroup = 0,
  });

  final int id;
  final String name;
  final Avatar? avatar;

  /// Пусто, если профессии нет в списке («Другое»).
  final List<Trade> trades;

  /// null, пока никто не оценил.
  final double? rating;

  /// Один район или несколько через запятую: «Чиланзар, Юнусабад».
  final String district;
  final int priceFrom;

  /// Цена за час. null, если мастер её не назвал.
  final int? hourPrice;
  final int reviewsCount;
  final String about;
  final String cover;
  final List<WorkCollection> collections;

  /// Сначала новые.
  final List<Work> works;

  /// Последние. Все и по страницам: `loadReviews`.
  final List<Review> reviews;

  /// Из чего сложился [rating], кроме отзывов.
  final MasterStats stats;

  /// Другие названия профессии, по которым мастера тоже надо находить.
  final List<String> searchWords;
  final bool freeThisWeek;

  /// Сейчас в сети.
  final bool online;

  /// Опыт: точное число лет или вариант из анкеты.
  final int? experienceYears;
  final Experience? experience;

  /// Где работает. null, если не отметил. У чужих мастеров округлена до
  /// километра, точная только у себя: `session.ownMaster`.
  final LatLng? point;

  /// Куда ездит. Пустая: куда угодно.
  final TravelZone zone;

  /// Новых заявок сейчас не берёт: записаться нельзя.
  final bool isPaused;

  /// Сколько из 10 заявок принимает. null, пока заявок мало.
  final int? acceptsOf10;

  /// Место в списках: сначала вся группа 0, потом 1 и 2. Решает сервер,
  /// внутри группы можно сортировать как угодно.
  final int listGroup;

  int get worksCount =>
      collections.fold(0, (sum, collection) => sum + collection.worksCount);

  /// Район может быть не один: «Чиланзар, Сергели».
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
