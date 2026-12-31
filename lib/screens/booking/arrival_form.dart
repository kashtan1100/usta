import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';

/// Мастер на месте вводит код клиента. Сам код не отправляется: неверных
/// попыток всего пять, и нажать нужно осознанно.
class ArrivalForm extends StatefulWidget {
  const ArrivalForm(this.booking, {super.key});

  final Booking booking;

  @override
  State<ArrivalForm> createState() => _ArrivalFormState();
}

class _ArrivalFormState extends State<ArrivalForm> {
  static const _length = 4;

  final _code = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final t = context.t;
    if (_code.text.length < _length) {
      setState(() => _error = t('booking.codeError'));
      return;
    }
    // Форма исчезнет вместе с ожиданием, а сообщение нужно и после.
    final screen = Navigator.of(context).context;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final booking = await bookings.arrive(widget.booking, _code.text);
      if (screen.mounted) {
        showAppMessage(
          screen,
          t(
            booking.isLate ?? false
                ? 'booking.arrivedLate'
                : 'booking.arrivedOnTime',
          ),
        );
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.code == 'wrongArrivalCode') _code.clear();
      setState(() => _error = t.error(error));
      // Запись могла измениться: клиент отметил неявку.
      if (error.left == null && error.wait == null) await bookings.load();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final until = widget.booking.onTimeUntil;
    return AppCard(
      selected: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Text(t('booking.enterCode'), style: context.text.name),
          Text(
            [
              t('booking.enterCodeHint'),
              if (until != null)
                DateTime.now().isAfter(until)
                    ? t('booking.arriveLate')
                    : t('booking.arriveUntil', {'time': t.deadline(until)}),
            ].join('. '),
            style: context.text.caption,
          ),
          AppCodeField(
            label: t('booking.enterCode'),
            controller: _code,
            errorText: _error,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: _send,
          ),
          AppButton(
            label: t('booking.confirmArrival'),
            loading: _sending,
            onPressed: _send,
          ),
        ],
      ),
    );
  }
}
