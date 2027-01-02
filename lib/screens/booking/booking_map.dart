import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/links.dart';
import '../../data/session.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/translations.dart';
import '../../l10n/zone_labels.dart';
import '../../models/booking.dart';
import '../../models/chat.dart';
import '../../models/schedule.dart';
import '../../models/trip.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';

/// Насколько точна примерная точка клиента, метров.
const _areaRadius = 1000.0;

/// Место записи на карте. До ответа мастера это круг с аватаром клиента
/// посередине, после булавка. Мастер видит ещё себя, свою зону и другие
/// записи этого дня: у них только время, чьи они, здесь не важно.
///
/// Без [controller] это картинка для карточки.
class BookingMap extends StatelessWidget {
  const BookingMap(
    this.booking, {
    super.key,
    this.me,
    this.visits = const [],
    this.controller,
    // Сверху подпись «Открыть карту».
    this.fitPadding = const EdgeInsets.fromLTRB(44, 68, 44, 40),
  });

  final Booking booking;

  /// Где мастер: в анкете или сейчас.
  final LatLng? me;
  final List<DayVisit> visits;
  final MapController? controller;
  final EdgeInsets fitPadding;

  /// Что должно поместиться: круг целиком, мастер и его другие записи.
  static List<LatLng> bounds(
    Booking booking,
    LatLng? me,
    List<DayVisit> visits,
  ) => [
    if (booking.point case final point?)
      point
    else if (booking.area case final area?)
      for (final bearing in const [0.0, 90.0, 180.0, -90.0])
        AppMapCircle(area, _areaRadius).edge(bearing),
    ?me,
    for (final visit in visits) ?visit.point,
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final point = booking.point;
    final area = booking.area;
    final master = booking.toMe ? session.ownMaster : null;
    final zone = master?.zone;
    final clientName = t.clientName(booking);
    // В одном доме могут быть две записи.
    final times = <LatLng, List<String>>{};
    for (final visit in visits) {
      if (visit.point case final place?) {
        (times[place] ??= []).add(rangeLabel(visit.starts, visit.ends));
      }
    }
    return AppMap(
      center: point ?? area ?? AppMap.start,
      label: t(point == null ? 'booking.area' : 'booking.point'),
      zoom: point == null ? 13 : 16,
      fit: bounds(booking, me, visits),
      fitPadding: fitPadding,
      controller: controller,
      interactive: controller != null,
      onAttribution: controller == null
          ? null
          : () => openLink(AppMapTiles.attributionLink),
      area: point == null ? area : null,
      areaRadius: _areaRadius,
      zone: zone == null || zone.isEmpty ? null : zone.onMap.asBackground,
      markers: [
        for (final MapEntry(key: place, value: labels) in times.entries)
          AppMapMarker(
            point: place,
            size: _VisitMark.size(labels.length),
            child: _VisitMark(labels),
          ),
        if (me != null && master != null)
          AppMapMarker(
            point: me!,
            child: _PersonMark(
              label: t('trip.me'),
              color: appZoneColors(context).primary,
              child: MasterAvatar(master, size: 36),
            ),
          ),
        if (point != null)
          AppMapMarker.pin(point)
        else if (area != null)
          AppMapMarker(
            point: area,
            child: _PersonMark(
              label: clientName,
              color: appZoneColors(context).surface,
              child: MasterAvatar.peer(
                ChatPeer.booking(booking),
                name: clientName,
                size: 36,
              ),
            ),
          ),
      ],
    );
  }
}

/// Аватар в рамке: бирюзовая у самого мастера.
class _PersonMark extends StatelessWidget {
  const _PersonMark({
    required this.label,
    required this.color,
    required this.child,
  });

  final String label;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    excludeSemantics: true,
    child: Center(
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: child,
      ),
    ),
  );
}

/// Время другой записи: «12–15».
class _VisitMark extends StatelessWidget {
  const _VisitMark(this.times);

  final List<String> times;

  /// Метка квадратная, шрифт в ней от настроек телефона не растёт.
  static double size(int count) => count <= 2 ? 64 : 28.0 * count;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.t('trip.visit', {'time': times.join(', ')}),
    excludeSemantics: true,
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: appZoneColors(context).inverse,
          borderRadius: BorderRadius.circular(AppRadius.image),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final time in times)
              Text(
                time,
                maxLines: 1,
                softWrap: false,
                textScaler: TextScaler.noScaling,
                style: context.text.captionStrong.copyWith(
                  color: appZoneColors(context).onInverse,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
