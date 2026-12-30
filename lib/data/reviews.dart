import '../models/rating.dart';
import '../models/review.dart';
import 'api.dart';
import 'json.dart';
import 'paged.dart';
import 'session.dart';

/// Отзывы мастера и то, из чего сложился рейтинг. Хранит и считает сервер.
/// Отправить свой отзыв: `bookings.review`.

/// Отзывы мастера, сначала новые. С [stars] только с этой оценкой.
/// [onCounts]: сколько каких оценок, от этого фильтра не зависит.
Future<ListPage<Review>> loadReviews(
  int masterId, {
  int? stars,
  Object? before,
  required void Function(Map<int, int> byStars) onCounts,
}) async {
  final query = [
    if (stars != null) 'stars=$stars',
    if (before != null) 'before=$before',
  ].join('&');
  final json = await api.send(
    'GET',
    '/masters/$masterId/reviews${query.isEmpty ? '' : '?$query'}',
  ) as Json;
  onCounts({
    for (final MapEntry(:key, :value) in (json['byStars'] as Json).entries)
      int.parse(key): value as int,
  });
  return (
    items: [
      for (final item in json['items'] as List) reviewFromJson(item as Json),
    ],
    next: json['next'] as Object?,
  );
}

/// Что повлияло на рейтинг вошедшего мастера, сначала новое.
Future<ListPage<RatingEvent>> loadRatingEvents(Object? before) async {
  final json = await session.request(
    'GET',
    '/me/rating${before == null ? '' : '?before=$before'}',
  ) as Json;
  return (
    items: [
      for (final item in json['items'] as List)
        ratingEventFromJson(item as Json),
    ],
    next: json['next'] as Object?,
  );
}
