import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/bookings.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../models/booking.dart';
import '../ui_kit/ui_kit.dart';

/// «Отказать» и «Принять» под новой заявкой мастера.
class BookingAnswer extends StatefulWidget {
  const BookingAnswer(this.booking, {super.key});

  final Booking booking;

  @override
  State<BookingAnswer> createState() => _BookingAnswerState();
}

class _BookingAnswerState extends State<BookingAnswer> {
  /// Ответ, который сейчас отправляем.
  bool? _accepting;

  Future<void> _answer({required bool accept}) async {
    if (_accepting != null) return;
    final t = context.t;
    if (!accept) {
      final confirmed = await showAppConfirm(
        context,
        title: t('booking.declineTitle'),
        text: t('booking.declineText'),
        confirmLabel: t('booking.decline'),
        cancelLabel: t('common.back'),
      );
      if (!confirmed || !mounted) return;
    }
    // Кнопки исчезнут вместе с новой заявкой, а сообщение нужно и после.
    final screen = Navigator.of(context).context;
    setState(() => _accepting = accept);
    final message = await changeBooking(
      t,
      () => accept
          ? bookings.accept(widget.booking)
          : bookings.decline(widget.booking),
      success: accept ? 'booking.accepted' : 'booking.declined',
    );
    if (mounted) setState(() => _accepting = null);
    if (screen.mounted) showAppMessage(screen, message);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Row(
      spacing: AppSpacing.md,
      children: [
        Expanded(
          child: AppButton(
            label: t('booking.decline'),
            kind: AppButtonKind.secondary,
            loading: _accepting == false,
            onPressed: () => _answer(accept: false),
          ),
        ),
        Expanded(
          child: AppButton(
            label: t('booking.accept'),
            loading: _accepting == true,
            onPressed: () => _answer(accept: true),
          ),
        ),
      ],
    );
  }
}

/// Меняет запись и возвращает, что показать: [success] или причину отказа.
/// При отказе запись уже другая, поэтому сразу берём свежие.
Future<String> changeBooking(
  Translations t,
  Future<Booking> Function() change, {
  required String success,
}) async {
  try {
    await change();
    return t(success);
  } on ApiException catch (error) {
    bookings.load();
    return t.error(error);
  }
}
