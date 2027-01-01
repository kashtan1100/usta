import 'package:latlong2/latlong.dart';

import 'master.dart';

/// Сколько километров по прямой.
double kilometers(LatLng from, LatLng to) => const Distance()(from, to) / 1000;

/// Далеко ли мастер. null, если он или клиент не отметил себя на карте.
/// Точка мастера округлена сервером до километра, поэтому только примерно.
double? masterDistance(Master master, LatLng? from) {
  final point = master.point;
  return from == null || point == null ? null : kilometers(from, point);
}

/// Мастера рядом: и ближе, и с хорошим рейтингом.
///
/// Каждая недостающая до пятёрки звезда это как лишние [_starKm]: мастер
/// с 4,9 за пять километров важнее, чем с 3,5 за углом. Мало отзывов: рейтингу
/// верим меньше. Кто не отметил себя на карте, считается не близким
/// и не далёким.
///
/// Кто часто отказывает или на паузе, тот ниже всех остальных
/// ([Master.listGroup]), как бы близко ни был.
///
/// Без [from] порядок остаётся как у сервера: по группам и по рейтингу.
List<Master> sortNearby(List<Master> masters, LatLng? from) {
  if (from == null) return masters;
  final scores = {
    for (final (index, master) in masters.indexed)
      master: (
        (masterDistance(master, from) ?? _unknownKm) +
            (5 - _trustedRating(master)) * _starKm,
        index,
      ),
  };
  return [...masters]..sort((a, b) {
    final group = a.listGroup - b.listGroup;
    if (group != 0) return group;
    final (first, firstIndex) = scores[a]!;
    final (second, secondIndex) = scores[b]!;
    final order = first.compareTo(second);
    return order == 0 ? firstIndex - secondIndex : order;
  });
}

const _starKm = 5.0;
const _unknownKm = 8.0;

/// Как будто у каждого есть ещё пять отзывов на 4,3.
double _trustedRating(Master master) {
  final count = master.rating == null ? 0 : master.reviewsCount;
  return ((master.rating ?? 0) * count + 4.3 * 5) / (count + 5);
}
