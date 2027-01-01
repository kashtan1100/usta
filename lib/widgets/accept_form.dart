import 'package:flutter/material.dart';

import '../l10n/booking_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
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

class _AcceptForm extends StatefulWidget {
  const _AcceptForm(this.booking);

  final Booking booking;

  @override
  State<_AcceptForm> createState() => _AcceptFormState();
}

class _AcceptFormState extends State<_AcceptForm> {
  late VisitTime _time = BookingTimeForm.initial(widget.booking);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final booking = widget.booking;
    final price = booking.travel?.openPrice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xl,
      children: [
        Text(
          '${t.clientName(booking)}. ${t.bookingWhen(booking)}',
          style: context.text.body,
        ),
        BookingTimeForm(
          booking: booking,
          value: _time,
          onChanged: (time) => setState(() => _time = time),
        ),
        if (booking.rivals > 0)
          Text(
            t('visit.rivals', {'count': booking.rivals}),
            style: context.text.body,
          ),
        if (booking.isDeal)
          Text(
            price == null
                ? t('travel.freeText')
                : t('travel.acceptText', {'price': t.sum(price)}),
            style: context.text.body,
          ),
        AppButton(
          label: price == null
              ? t('booking.accept')
              : t('travel.accept', {'price': t.sum(price)}),
          onPressed: () => Navigator.of(context).pop(_time),
        ),
      ],
    );
  }
}
