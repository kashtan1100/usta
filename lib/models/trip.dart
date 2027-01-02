import 'dart:math';

import 'package:latlong2/latlong.dart';

import 'booking.dart';
import 'nearby.dart';
import 'schedule.dart';

/// Сколько мастеру ехать до клиента. До ответа место известно до километра,
/// поэтому и расстояние примерное.
class Trip {
  const Trip(this.km, {this.fromZone = false});

  /// По прямой.
  final double km;

  /// Своего места у мастера нет: считали от середины его зоны.
  final bool fromZone;

  int get minutes => driveMinutes(km);
}

/// Дорога до [booking] от места мастера [from]. Без него от середины зоны:
/// это расстояние знает сервер. null, если записался я сам, заявка закрыта
/// или считать не от чего.
Trip? tripTo(Booking booking, LatLng? from) {
  if (!booking.toMe || !booking.status.isActive) return null;
  final to = booking.place;
  if (to != null && from != null) return Trip(kilometers(from, to));
  final km = booking.travel?.distanceKm;
  return km == null ? null : Trip(km.toDouble(), fromZone: true);
}

/// Примерно сколько минут ехать на машине, если по прямой [km]. Считаем сами,
/// без пробок: дорога длиннее прямой, первые километры это город, дальше
/// трасса, и ещё пять минут найти дом. Округляем вверх.
int driveMinutes(double km) {
  final road = km * 1.35;
  final city = min(road, 15.0);
  final minutes = 5 + city / 25 * 60 + (road - city) / 60 * 60;
  final step = minutes > 60 ? 10 : 5;
  return (minutes / step).ceil() * step;
}

/// Другая принятая запись мастера в тот же день. [point] null, если клиент
/// не отметил место на карте.
typedef DayVisit = ({DateTime starts, DateTime ends, LatLng? point});

/// Куда ещё мастер едет в день [booking], по порядку. Пока заявке подбирают
/// другое время, дня у неё нет, и список пустой.
List<DayVisit> dayVisits(Booking booking, Iterable<Booking> all) => [
  if (booking.toMe && booking.status.isActive && !booking.isMoving)
    for (final other in all)
      if (other.toMe &&
          other.id != booking.id &&
          (other.status == BookingStatus.accepted ||
              other.status == BookingStatus.working))
        for (final (starts, ends) in other.visitTimes)
          if (dayOf(starts) == booking.day)
            (starts: starts, ends: ends, point: other.point),
]..sort((a, b) => a.starts.compareTo(b.starts));
