/// Что понравилось, можно отметить несколько.
enum ReviewTag {
  onTime,
  clean,
  fairPrice,
  polite,
  quality;

  String get labelKey => 'review.$name';
}

class Review {
  const Review({
    required this.author,
    required this.stars,
    required this.text,
    this.tags = const [],
    this.photos = const [],
  });

  /// null: отзыв оставил сам пользователь. Имени клиента приложение не знает.
  final String? author;
  final int stars;

  /// Может быть пустым: обязательна только оценка.
  final String text;
  final List<ReviewTag> tags;

  /// Фото результата, имена рисунков для `AppImage`.
  final List<String> photos;
}
