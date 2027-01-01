import 'avatar.dart';

/// Что понравилось, можно отметить несколько.
enum ReviewTag {
  onTime,
  clean,
  fairPrice,
  polite,
  quality;

  String get labelKey => 'review.$name';
}

/// Отзыв клиента.
class Review {
  const Review({
    required this.author,
    required this.stars,
    required this.text,
    this.avatar,
    this.tags = const [],
    this.photos = const [],
    this.at,
    this.isPaid = false,
    this.isLarge = false,
  });

  /// null: отзыв самого пользователя, подпись «Вы».
  /// Пусто: клиент не назвал имя.
  final String? author;

  /// Фото автора. null: нет или отзыв ещё не отправили.
  final Avatar? avatar;
  final int stars;

  /// Может быть пустым: обязательна только оценка.
  final String text;
  final List<ReviewTag> tags;

  /// Фото результата, имена рисунков для `AppImage`.
  final List<String> photos;

  /// Когда оставили. null у отзыва, который ещё не отправили.
  final DateTime? at;

  /// Работу оплатили через Usta. У старых отзывов false.
  final bool isPaid;

  /// Крупный заказ. Точную сумму сервер не отдаёт.
  final bool isLarge;
}
