import 'package:flutter/material.dart';

import '../l10n/booking_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../l10n/trip_labels.dart';
import '../models/booking.dart';
import '../ui_kit/ui_kit.dart';
import 'visit_time_form.dart';

/// Мастер принимает заявку: подтверждает время и видит, что будет дальше.
/// null: передумал.
Future<VisitTime?> showAcceptForm(BuildContext context, Booking booking) =>
    showAppSheet<VisitTime>(
      context,
      title: context.t('visit.title'),
      builder: (_) => _AcceptForm(booking),
    );

/// Мастер переносит заявку или принятую запись на время, которое клиент
/// отметил сам, и уточняет часы. [initial]: что уже выбрано.
Future<VisitTime?> showShiftForm(
  BuildContext context,
  Booking booking,
  VisitTime initial,
) => showAppSheet<VisitTime>(
  context,
  title: context.t('spare.shift'),
  builder: (_) => _AcceptForm(booking, shiftTo: initial),
);

class _AcceptForm extends StatefulWidget {
  const _AcceptForm(this.booking, {this.shiftTo});

  final Booking booking;

  /// Не принимаем, а переносим.
  final VisitTime? shiftTo;

  @override
  State<_AcceptForm> createState() => _AcceptFormState();
}

class _AcceptFormState extends State<_AcceptForm> {
  late VisitTime _time =
      widget.shiftTo ?? BookingTimeForm.initial(widget.booking);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final booking = widget.booking;
    final isShift = widget.shiftTo != null;
    final trip = t.tripNote(booking);
    final price = isShift
        ? booking.agreedPrice ?? booking.clientPrice
        : booking.travel?.openPrice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xl,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.xxs,
          children: [
            Text(
              '${t.clientName(booking)}. ${t.bookingWhen(booking)}',
              style: context.text.body,
            ),
            if (trip != null) Text(trip, style: context.text.caption),
          ],
        ),
        BookingTimeForm(
          booking: booking,
          onlySpare: isShift,
          value: _time,
          onChanged: (time) => setState(() => _time = time),
        ),
        if (isShift && !booking.isMoving)
          Text(t('spare.shiftWarn'), style: context.text.body),
        if (!isShift && booking.rivals > 0)
          Text(
            t('visit.rivals', {'count': booking.rivals}),
            style: context.text.body,
          ),
        if (isShift ? price != null && price > 0 : booking.isDeal)
          Text(
            price == null
                ? t('travel.freeText')
                : t('travel.acceptText', {'price': t.sum(price)}),
            style: context.text.body,
          ),
        AppButton(
          label: isShift
              ? t('spare.shift')
              : price == null
              ? t('booking.accept')
              : t('travel.accept', {'price': t.sum(price)}),
          onPressed: () => Navigator.of(context).pop(_time),
        ),
      ],
    );
  }
}
