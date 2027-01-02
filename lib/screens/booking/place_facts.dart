import 'package:flutter/material.dart';

import '../../data/session.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../l10n/travel_labels.dart';
import '../../l10n/trip_labels.dart';
import '../../models/booking.dart';
import '../../models/chat.dart';
import '../../models/nearby.dart';
import '../../models/schedule.dart';
import '../../models/travel_zone.dart';
import '../../models/trip.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';

/// Что мастеру знать о дороге: где это, сколько ехать, его ли зона, сколько
/// за проезд и куда он ещё едет в этот день. Значки слева те же, что на карте.
class PlaceFacts extends StatelessWidget {
  const PlaceFacts(
    this.booking, {
    super.key,
    required this.trip,
    this.isNow = false,
    this.visits = const [],
  });

  final Booking booking;
  final Trip? trip;

  /// Считали от места, где мастер сейчас, а не из анкеты.
  final bool isNow;
  final List<DayVisit> visits;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final trip = this.trip;
    final master = session.ownMaster;
    final place = booking.place;
    final isAsked = booking.isWaiting || booking.isMoving;
    final zone = isAsked ? t.zoneText(booking) : null;
    final fee = t.travelEstimate(booking);
    final name = t.clientName(booking);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        if (booking.address.isNotEmpty)
          _Fact(
            mark: const AppIcon(AppIcons.pinFilled),
            title: booking.address,
            hint: place == null ? t('trip.addressOnly') : null,
          )
        else
          _Fact(
            mark: place == null
                ? const AppIcon(AppIcons.pin)
                : MasterAvatar.peer(
                    ChatPeer.booking(booking),
                    name: name,
                    size: _Fact.markSize,
                  ),
            title: t(place == null ? 'travel.noPointToMe' : 'booking.area'),
            hint: t(
              booking.isDeal ? 'travel.addressLater' : 'booking.addressLater',
            ),
          ),
        if (trip != null)
          _Fact(
            mark: trip.fromZone || master == null
                ? const AppIcon(AppIcons.route)
                : MasterAvatar(master, size: _Fact.markSize),
            title: t.tripText(trip),
            hint: t(
              trip.fromZone
                  ? 'trip.hintZone'
                  : isNow
                  ? 'trip.hintNow'
                  : 'trip.hintProfile',
            ),
          )
        else if (place != null)
          _Fact(mark: const AppIcon(AppIcons.route), title: t('trip.noOrigin')),
        if (zone != null)
          _Fact(
            mark: AppZoneMark(switch (booking.travel?.level) {
              TravelLevel.inside => AppZoneTone.inside,
              TravelLevel.near => AppZoneTone.near,
              _ => AppZoneTone.outside,
            }),
            title: zone,
            hint: fee,
          ),
        if (visits.isNotEmpty) _day(context),
      ],
    );
  }

  Widget _day(BuildContext context) {
    final t = context.t;
    final place = booking.place;
    String times(Iterable<DayVisit> list) =>
        list.map((visit) => rangeLabel(visit.starts, visit.ends)).join(', ');
    final onMap = [
      for (final visit in visits)
        if (visit.point case final point? when place != null)
          (visit: visit, km: kilometers(place, point)),
    ]..sort((a, b) => a.km.compareTo(b.km));
    final missing = visits.where((visit) => visit.point == null);
    return _Fact(
      mark: const AppIcon(AppIcons.calendar),
      title: t('trip.day', {'times': times(visits)}),
      hint: [
        if (onMap.firstOrNull case final nearest?)
          t('trip.dayNear', {
            'time': times([nearest.visit]),
            'distance': t.distance(nearest.km),
          }),
        if (missing.isNotEmpty) t('trip.dayNoPoint', {'times': times(missing)}),
      ].join('. '),
    );
  }
}

/// Значок и одна мысль с пояснением.
class _Fact extends StatelessWidget {
  const _Fact({required this.mark, required this.title, this.hint});

  static const markSize = 28.0;

  final Widget mark;
  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.lg,
    children: [
      SizedBox(
        width: markSize,
        child: Center(heightFactor: 1, child: ExcludeSemantics(child: mark)),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.text.label),
            if (hint case final hint? when hint.isNotEmpty)
              Text(hint, style: context.text.caption),
          ],
        ),
      ),
    ],
  );
}
