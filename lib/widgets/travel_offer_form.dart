import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/bookings.dart';
import '../l10n/error_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../l10n/travel_labels.dart';
import '../models/booking.dart';
import '../ui_kit/ui_kit.dart';
import 'visit_time_form.dart';

/// Назвать свою цену за проезд. Сама отправляет и говорит, что получилось.
Future<void> showTravelOffer(BuildContext context, Booking booking) async {
  final screen = Navigator.of(context).context;
  final t = context.t;
  final message = await showAppSheet<String>(
    context,
    title: t(
      booking.travel?.openPrice == null ? 'travel.offer' : 'travel.offerOwn',
    ),
    builder: (_) => _OfferForm(booking),
  );
  if (message != null && screen.mounted) {
    showAppMessage(screen, message, buttonRows: 2);
  }
}

class _OfferForm extends StatefulWidget {
  const _OfferForm(this.booking);

  final Booking booking;

  @override
  State<_OfferForm> createState() => _OfferFormState();
}

class _OfferFormState extends State<_OfferForm> {
  /// Мастеру сразу подставляем подсказку сервера, клиент торгуется сам.
  late int? _price = widget.booking.toMe
      ? widget.booking.travel!.suggestedPrice
      : null;

  /// Мастер вместе с ценой подтверждает и время.
  late VisitTime? _visit = widget.booking.toMe
      ? BookingTimeForm.initial(widget.booking)
      : null;
  String? _error;
  bool _sending = false;

  Future<void> _send() async {
    if (_sending) return;
    final t = context.t;
    final price = _price;
    final travel = widget.booking.travel!;
    if (price == null || price == travel.openPrice) {
      setState(
        () => _error = t(
          price == null ? 'profile.priceError' : 'travel.samePrice',
        ),
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final navigator = Navigator.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await bookings.offer(widget.booking, price, _visit);
      if (mounted) navigator.pop(t('travel.offered'));
    } on ApiException catch (error) {
      // Здесь можно исправить цену или повторить, остальное значит,
      // что запись уже другая.
      final canRetry = const {
        'travelPrice',
        ApiException.offline,
        ApiException.server,
      }.contains(error.code);
      if (!canRetry) await bookings.load();
      if (!mounted) return;
      if (!canRetry) {
        navigator.pop(t.error(error));
        return;
      }
      setState(() {
        _sending = false;
        _error = t.error(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final toMe = widget.booking.toMe;
    final travel = widget.booking.travel!;
    final distance = t.travelDistance(travel.distanceKm, travel.beyondKm);
    final now = travel.openPrice;
    final suggested = travel.suggestedPrice;
    final (min, max) = (travel.minPrice, travel.maxPrice);
    final price = _price;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        if (distance != null) Text(distance, style: context.text.caption),
        if (now != null)
          Text(
            t('travel.priceNow', {'price': t.sum(now)}),
            style: context.text.body,
          ),
        AppAmountField(
          label: t('travel.priceLabel'),
          value: price,
          errorText: _error,
          onChanged: (value) => setState(() {
            _price = value;
            _error = null;
          }),
        ),
        Text(
          [
            if (suggested != null)
              t('travel.suggested', {'price': t.sum(suggested)}),
            if (min != null && max != null)
              t('travel.range', {'min': t.sum(min), 'max': t.sum(max)}),
          ].join('. '),
          style: context.text.caption,
        ),
        if (_visit case final visit?)
          BookingTimeForm(
            booking: widget.booking,
            value: visit,
            onChanged: (visit) => setState(() => _visit = visit),
          ),
        Text(
          toMe
              ? t('travel.offerToMe')
              : price == null
              ? t('travel.offerMine')
              : t('travel.offerMinePrice', {'price': t.sum(price)}),
          style: context.text.body,
        ),
        AppButton(
          label: t('travel.sendOffer'),
          loading: _sending,
          onPressed: _send,
        ),
      ],
    );
  }
}
