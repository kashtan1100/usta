import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/links.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';

/// Куда ехать. Мастеру до ответа виден только район: круг в километр
/// и расстояние от него самого. Точный адрес присылает сервер, когда заявка
/// принята, а после отказа и отмены не присылает ничего: [isEmpty].
class BookingPlace extends StatelessWidget {
  const BookingPlace(this.booking, {super.key});

  final Booking booking;

  /// Показывать нечего.
  static bool isEmpty(Booking booking) =>
      booking.address.isEmpty && !(booking.toMe && booking.isWaiting);

  Future<void> _openRoute(BuildContext context) async {
    final opened = await openRoute(booking.point!);
    if (!opened && context.mounted) {
      showAppMessage(context, context.t('error.openMaps'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final point = booking.point;
    final area = booking.area;
    // О проезде договариваются по расстоянию от зоны, оно в [BookingTravel].
    // Второе, от мастера, рядом только путало бы.
    final distance = booking.isDeal ? null : clientDistance(booking);
    final canGo =
        booking.toMe &&
        booking.status.isActive &&
        !booking.isWaiting &&
        !booking.isMoving;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (point != null || area != null)
            SizedBox(
              height: 160,
              child: AppMap(
                center: point ?? area!,
                label: t(point == null ? 'booking.area' : 'booking.point'),
                zoom: point == null ? 13 : 16,
                area: point == null ? area : null,
                interactive: false,
                markers: [if (point != null) AppMapMarker.pin(point)],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.lg,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('field.address'), style: context.text.small),
                    if (distance != null)
                      Text(
                        t('booking.fromMe', {'distance': t.distance(distance)}),
                        style: context.text.label,
                      ),
                    Text(
                      booking.address.isEmpty
                          ? t(
                              booking.isDeal
                                  ? 'travel.addressLater'
                                  : 'booking.addressLater',
                            )
                          : booking.address,
                      style: context.text.body,
                    ),
                  ],
                ),
                if (canGo && point != null)
                  AppButton(
                    label: t('booking.route'),
                    icon: AppIcons.route,
                    kind: AppButtonKind.secondary,
                    onPressed: () => _openRoute(context),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
