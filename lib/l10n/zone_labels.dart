import '../models/travel_zone.dart';
import '../ui_kit/components/app_map_zone.dart';
import 'formats.dart';
import 'translations.dart';

/// Зона мастера словами.
extension ZoneLabels on Translations {
  /// Коротко для кабинета: «В радиусе 5 км, чуть дальше ещё 3 км».
  String zoneSummary(TravelZone zone) {
    if (zone.isEmpty) return this('zone.anywhere');
    final circles = zone.circles;
    final text = circles.length == 1
        ? this('zone.within', {'distance': kilometers(circles.first.radiusKm)})
        : this('zone.circles', {'count': circles.length});
    if (zone.isStrict) return this('zone.withStrict', {'zone': text});
    return zone.nearKm == 0
        ? text
        : this('zone.withNear', {
            'zone': text,
            'distance': kilometers(zone.nearKm),
          });
  }
}

/// Зона для карты.
extension ZoneOnMap on TravelZone {
  /// Зона в том виде, который рисует карта.
  AppMapZone get onMap => AppMapZone([
    for (final circle in circles)
      AppMapCircle(circle.center, circle.radiusKm * 1000),
  ], near: nearKm * 1000);
}
