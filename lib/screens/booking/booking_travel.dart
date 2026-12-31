import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../l10n/travel_labels.dart';
import '../../models/booking.dart';
import '../../models/schedule.dart';
import '../../models/travel.dart';
import '../../ui_kit/ui_kit.dart';

/// Плата за проезд: о какой цене речь, чья очередь, как договаривались
/// и что с деньгами. Только если о проезде договариваются: `booking.isDeal`.
class BookingTravel extends StatelessWidget {
  const BookingTravel(this.booking, {super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final travel = booking.travel!;
    final payment = travel.payment;
    final distance = t.travelDistance(travel.distanceKm, travel.beyondKm);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xxs,
            children: [
              Text(t('travel.title'), style: context.text.name),
              if (payment?.isTest ?? false)
                AppStatusLabel(t('travel.test'), tone: AppStatusTone.waiting),
            ],
          ),
          _price(context),
          if (booking.isWaiting && !travel.agreed) ..._open(context),
          if (payment != null) _payment(context, payment),
          if (distance != null)
            Text(distance, style: context.text.caption)
          else if (booking.isWaiting)
            Text(
              t(booking.toMe ? 'travel.noPointToMe' : 'travel.unknown'),
              style: context.text.caption,
            ),
          if (travel.offers.length > 1) _history(context),
        ],
      ),
    );
  }

  Widget _price(BuildContext context) {
    final t = context.t;
    final travel = booking.travel!;
    final price = travel.price;
    final last = travel.offers.lastOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          price == null
              ? t('travel.noPrice')
              : price == 0
              ? t('travel.free')
              : t.sum(price),
          style: price == null ? context.text.label : context.text.title,
        ),
        if (!travel.agreed && last != null)
          Text(
            t.offeredBy(last, toMe: booking.toMe),
            style: context.text.caption,
          ),
      ],
    );
  }

  /// Пока договариваются: кого ждём и что будет дальше.
  List<Widget> _open(BuildContext context) {
    final t = context.t;
    final travel = booking.travel!;
    final toMe = booking.toMe;
    final price = travel.openPrice;
    final text = context.text;
    return [
      Text(
        [
          t(
            booking.needsAnswer
                ? 'travel.turnMine'
                : toMe
                ? 'travel.turnClient'
                : 'travel.turnMaster',
          ),
          if (price == null)
            t(toMe ? 'travel.firstToMe' : 'travel.firstMine')
          else if (travel.chargeOnAccept)
            t(toMe ? 'travel.chargeToMe' : 'travel.chargeMine', {
              'price': t.sum(price),
            })
          else if (!toMe)
            t('travel.chargeNow', {'price': t.sum(price)}),
        ].join('. '),
        style: text.body,
      ),
      if (price != null)
        Text(
          travel.offersLeft == 0
              ? t('travel.offersOver')
              : t('travel.offersLeft', {'count': travel.offersLeft}),
          style: text.caption,
        ),
    ];
  }

  Widget _payment(BuildContext context, TravelPayment payment) {
    final t = context.t;
    final (title, hints) = t.paymentText(booking, payment);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xxs,
      children: [
        Text(
          title,
          style: payment.status == PaymentStatus.failed
              ? context.text.label.copyWith(color: context.colors.danger)
              : context.text.label,
        ),
        for (final hint in hints) Text(hint, style: context.text.body),
      ],
    );
  }

  /// Все цены по порядку, последняя внизу.
  Widget _history(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xxs,
      children: [
        Text(t('travel.history'), style: context.text.small),
        for (final offer in booking.travel!.offers)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Text(
                  '${offer.byMaster == booking.toMe ? t('travel.me') : t(offer.byMaster ? 'booking.master' : 'booking.client')}'
                  ', ${t.time(toTashkent(offer.at))}',
                  style: context.text.body,
                ),
              ),
              Text(t.sum(offer.price), style: context.text.label),
            ],
          ),
      ],
    );
  }
}
