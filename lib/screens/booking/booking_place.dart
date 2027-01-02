import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/links.dart';
import '../../data/session.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';
import 'booking_map.dart';
import 'place_facts.dart';
import 'place_map_screen.dart';

/// Куда ехать. Мастеру до ответа виден только район: круг в километр,
/// сколько туда ехать и его ли это зона. Точный адрес присылает сервер, когда
/// заявка принята, а после отказа и отмены не присылает ничего: [isEmpty].
///
/// Мастер открывает карту нажатием: [PlaceMapScreen].
class BookingPlace extends StatelessWidget {
  const BookingPlace(this.booking, {super.key});

  final Booking booking;

  /// Показывать нечего.
  static bool isEmpty(Booking booking) =>
      booking.address.isEmpty &&
      !(booking.toMe && (booking.isWaiting || booking.isMoving));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final isTrip = booking.toMe && booking.status.isActive;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (booking.place != null)
            SizedBox(
              height: isTrip ? 200 : 160,
              child: isTrip
                  ? _OpenMap(
                      onTap: () => openScreen(context, PlaceMapScreen(booking)),
                      child: BookingMap(booking, me: session.ownMaster?.point),
                    )
                  : BookingMap(booking),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.lg,
              children: [
                if (isTrip)
                  PlaceFacts(booking, trip: myTrip(booking))
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t('field.address'), style: context.text.small),
                      Text(booking.address, style: context.text.body),
                    ],
                  ),
                if (RouteButton.isNeeded(booking)) RouteButton(booking),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Карта-картинка, которая нажимается целиком, с подписью об этом.
class _OpenMap extends StatelessWidget {
  const _OpenMap({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final label = context.t('trip.open');
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap),
          ),
          Positioned(
            right: AppSpacing.sm,
            top: AppSpacing.sm,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.image),
                ),
                child: Text(
                  label,
                  style: context.text.captionStrong.copyWith(
                    color: context.colors.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// «Маршрут»: карты устройства от места, где мастер сейчас. Есть, только
/// когда точное место уже известно и ехать ещё нужно.
class RouteButton extends StatelessWidget {
  const RouteButton(
    this.booking, {
    super.key,
    this.kind = AppButtonKind.secondary,
  });

  final Booking booking;
  final AppButtonKind kind;

  static bool isNeeded(Booking booking) =>
      booking.toMe &&
      booking.point != null &&
      booking.status.isActive &&
      !booking.isWaiting &&
      !booking.isMoving;

  @override
  Widget build(BuildContext context) => AppButton(
    label: context.t('booking.route'),
    icon: AppIcons.route,
    kind: kind,
    onPressed: () async {
      final opened = await openRoute(booking.point!);
      if (!opened && context.mounted) {
        showAppMessage(context, context.t('error.openMaps'));
      }
    },
  );
}
