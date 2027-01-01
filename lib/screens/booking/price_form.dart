import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/money_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/payment.dart';
import '../../ui_kit/ui_kit.dart';

/// Сумма за работу без сметы. Мастер называет цену, клиент предлагает свою
/// или, если цены нет, сразу платит столько, о скольком договорились.
/// Сама отправляет и говорит, что получилось.
Future<void> showPriceForm(BuildContext context, Booking booking) async {
  final screen = Navigator.of(context).context;
  final t = context.t;
  final message = await showAppSheet<String>(
    context,
    title: t(
      booking.can(BookingAction.workOwn)
          ? 'money.payOwn'
          : !booking.toMe
          ? 'money.ownAmount'
          : booking.bill?.price == null
          ? 'travel.offer'
          : booking.bill?.byMaster ?? false
          ? 'money.editPrice'
          : 'travel.offerOwn',
    ),
    builder: (_) => _PriceForm(booking),
  );
  if (message != null && screen.mounted) showAppMessage(screen, message);
}

class _PriceForm extends StatefulWidget {
  const _PriceForm(this.booking);

  final Booking booking;

  @override
  State<_PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends State<_PriceForm> {
  late int? _price = _isOwn ? widget.booking.bill?.payment?.amount : null;
  int? _materials;
  String? _error;
  String? _materialsError;
  bool _sending = false;

  /// Вопрос перед списанием открыт: второе нажатие не откроет второй.
  bool _isAsking = false;

  /// Клиент не предлагает, а сразу платит.
  bool get _isOwn => widget.booking.can(BookingAction.workOwn);

  Future<void> _send() async {
    if (_sending || _isAsking) return;
    final t = context.t;
    final (price, materials) = (_price, _materials);
    final isSame = !_isOwn && price == widget.booking.bill?.price;
    final isTooMuch = price != null && (materials ?? 0) > price;
    if (price == null || isSame || isTooMuch) {
      setState(() {
        _error = price == null
            ? t('profile.priceError')
            : isSame
            ? t('travel.samePrice')
            : null;
        _materialsError = isTooMuch ? t('money.materialsError') : null;
      });
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final navigator = Navigator.of(context);
    setState(() {
      _error = null;
      _materialsError = null;
    });
    if (_isOwn) {
      _isAsking = true;
      final agreed = await showAppConfirm(
        context,
        title: t('money.payTitle', {'price': t.sum(price)}),
        text: t('money.payText'),
        confirmLabel: t('travel.pay', {'price': t.sum(price)}),
        cancelLabel: t('common.back'),
        isDanger: false,
      );
      _isAsking = false;
      if (!agreed || !mounted) return;
    }
    setState(() => _sending = true);
    try {
      final changed = _isOwn
          ? await bookings.workOwn(widget.booking, price)
          : await bookings.workOffer(
              widget.booking,
              price,
              materials: widget.booking.toMe ? materials : null,
            );
      if (!mounted) return;
      if (_isOwn && changed.bill?.payment?.status == PaymentStatus.failed) {
        setState(() {
          _sending = false;
          _error = t('travel.failedClosed');
        });
        return;
      }
      navigator.pop(t(_isOwn ? workPaidMessage(changed) : 'travel.offered'));
    } on ApiException catch (error) {
      // Здесь можно исправить сумму или повторить, остальное значит, что
      // запись уже другая.
      final canRetry = const {
        'workPrice',
        'paymentBusy',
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
    final bill = widget.booking.bill;
    final now = bill?.price;
    final (min, max) = (bill?.minPrice, bill?.maxPrice);
    final price = _price;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        if (now != null)
          Text(
            t('travel.priceNow', {'price': t.sum(now)}),
            style: context.text.body,
          ),
        AppAmountField(
          label: t('money.priceLabel'),
          value: price,
          errorText: _error,
          onChanged: (value) => setState(() {
            _price = value;
            _error = null;
          }),
        ),
        if (toMe)
          AppAmountField(
            label: t('money.materialsLabel'),
            value: _materials,
            errorText: _materialsError,
            onChanged: (value) => setState(() {
              _materials = value;
              _materialsError = null;
            }),
          ),
        if (min != null && max != null)
          Text(
            [
              t('travel.range', {'min': t.sum(min), 'max': t.sum(max)}),
              if (toMe) t('money.materialsHint'),
            ].join('. '),
            style: context.text.caption,
          ),
        Text(
          t(
            _isOwn
                ? 'money.ownHint'
                : toMe
                ? 'money.offerHintToMe'
                : 'money.offerHintMine',
          ),
          style: context.text.body,
        ),
        AppButton(
          label: !_isOwn
              ? t('travel.sendOffer')
              : price == null
              ? t('money.payOwn')
              : t('travel.pay', {'price': t.sum(price)}),
          loading: _sending,
          onPressed: _send,
        ),
      ],
    );
  }
}
