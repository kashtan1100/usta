import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/support.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/support_card.dart';

/// Мастер не согласен с неявкой и рассказывает, как было, или клиент
/// ([DisputeScreen.work]), что не так с работой. Макета нет.
/// Решение пока принимают вручную: `open_disputes` и
/// `open_work_problems` в базе.
class DisputeScreen extends StatefulWidget {
  const DisputeScreen(this.booking, {super.key}) : isWork = false;

  /// Клиент заплатил, а с работой проблема: деньги останавливаются.
  const DisputeScreen.work(this.booking, {super.key}) : isWork = true;

  final Booking booking;
  final bool isWork;

  @override
  State<DisputeScreen> createState() => _DisputeScreenState();
}

class _DisputeScreenState extends State<DisputeScreen> {
  final _reason = TextEditingController();
  bool _showError = false;
  bool _sending = false;

  String get _texts => widget.isWork ? 'problem' : 'dispute';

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
      final reason = _reason.text.trim();
      await (widget.isWork
          ? bookings.workProblem(widget.booking, reason)
          : bookings.dispute(widget.booking, reason));
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAppMessage(context, context.t.error(error));
      return;
    }
    if (!mounted) return;
    showAppMessage(context, context.t('$_texts.sent'));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('$_texts.title'),
      gap: AppSpacing.xl,
      bottom: AppButton(
        label: t('dispute.submit'),
        loading: _sending,
        onPressed: _send,
      ),
      children: [
        Text(t('$_texts.hint'), style: context.text.lead),
        AppTextField(
          label: t('$_texts.reason'),
          controller: _reason,
          errorText: _showError ? t('dispute.reasonError') : null,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          onChanged: (_) => setState(() => _showError = false),
        ),
        Text(t('$_texts.warning'), style: context.text.caption),
        AskSupportCard(
          topic: widget.isWork ? SupportTopic.work : SupportTopic.noShow,
          toMe: widget.booking.toMe,
          booking: widget.booking,
        ),
      ],
    );
  }
}
