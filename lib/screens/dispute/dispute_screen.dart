import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';

/// Мастер не согласен с неявкой и рассказывает, как было. Макета нет.
/// Решение пока принимают вручную: `open_disputes` в базе.
class DisputeScreen extends StatefulWidget {
  const DisputeScreen(this.booking, {super.key});

  final Booking booking;

  @override
  State<DisputeScreen> createState() => _DisputeScreenState();
}

class _DisputeScreenState extends State<DisputeScreen> {
  final _reason = TextEditingController();
  bool _showError = false;
  bool _sending = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_reason.text.trim().isEmpty) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _sending = true);
    try {
      await bookings.dispute(widget.booking, _reason.text.trim());
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAppMessage(context, context.t.error(error));
      return;
    }
    if (!mounted) return;
    showAppMessage(context, context.t('dispute.sent'));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('dispute.title'),
      gap: AppSpacing.xl,
      bottom: AppButton(
        label: t('dispute.submit'),
        loading: _sending,
        onPressed: _send,
      ),
      children: [
        Text(t('dispute.hint'), style: context.text.lead),
        AppTextField(
          label: t('dispute.reason'),
          controller: _reason,
          errorText: _showError ? t('dispute.reasonError') : null,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          onChanged: (_) => setState(() => _showError = false),
        ),
        Text(t('dispute.warning'), style: context.text.caption),
      ],
    );
  }
}
