import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/bookings.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/estimate.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_form.dart';

/// Клиент пишет, что изменить в смете. Сама отправляет.
Future<void> showAskChange(
  BuildContext context,
  Booking booking,
  Estimate estimate,
) => showAppFormSheet(
  context,
  title: context.t('estimate.ask'),
  builder: (_) => _AskForm(booking, estimate),
  buttonRows: 2,
);

class _AskForm extends StatefulWidget {
  const _AskForm(this.booking, this.estimate);

  final Booking booking;
  final Estimate estimate;

  @override
  State<_AskForm> createState() => _AskFormState();
}

class _AskFormState extends State<_AskForm> with BookingFormState {
  final _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (sending) return;
    final t = context.t;
    final comment = _comment.text.trim();
    if (comment.isEmpty) {
      setState(() => error = t('estimate.askError'));
      return;
    }
    await submit(() async {
      await bookings.changeEstimate(widget.booking, widget.estimate, comment);
      return t('estimate.asked');
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        AppTextField(
          label: t('estimate.askLabel'),
          controller: _comment,
          errorText: error,
          maxLines: 3,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) {
            if (error != null) setState(() => error = null);
          },
        ),
        AppButton(
          label: t('estimate.askSend'),
          loading: sending,
          onPressed: _send,
        ),
      ],
    );
  }
}
