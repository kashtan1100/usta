import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_answer.dart';
import 'pick_time_screen.dart';

/// Мастер предлагает клиенту другое время. Ближайшее свободное подставлено:
/// чаще всего остаётся нажать «Предложить».
///
/// Клиент сам отметил, когда ещё может: предлагать уже не главное, сначала
/// здесь одна кнопка.
class MoveOffer extends StatefulWidget {
  const MoveOffer(this.booking, {super.key});

  final Booking booking;

  /// Сколько вариантов можно предложить сразу.
  static const maxOptions = 3;

  @override
  State<MoveOffer> createState() => _MoveOfferState();
}

class _MoveOfferState extends State<MoveOffer> {
  /// Что поменял мастер. null: пока подсказка сервера, и она обновляется.
  List<VisitTime>? _edited;
  bool _sending = false;
  bool _isOpen = false;

  List<VisitTime> get _options =>
      _edited ??
      [
        for (final (:starts, ends: _) in widget.booking.move!.suggested)
          VisitTime(day: dayOf(starts), hours: [toTashkent(starts).hour]),
      ];

  Future<void> _pick([VisitTime? old]) async {
    final options = _options;
    final time = await Navigator.of(context).push(
      MaterialPageRoute<VisitTime>(
        builder: (_) => PickTimeScreen(widget.booking, initial: old),
      ),
    );
    if (time == null || !mounted) return;
    bool isSame(VisitTime other) =>
        other.day == time.day && other.hours.first == time.hours.first;
    setState(
      () => _edited =
          [
            for (final option in options)
              if (option != old && !isSame(option)) option,
            time,
          ]..sort(
            (a, b) => windowStart(
              a.day,
              a.hours.first,
            ).compareTo(windowStart(b.day, b.hours.first)),
          ),
    );
  }

  void _remove(VisitTime option) => setState(
    () => _edited = [
      for (final other in _options)
        if (other != option) other,
    ],
  );

  Future<void> _send() async {
    if (_sending) return;
    final screen = Navigator.of(context).context;
    setState(() => _sending = true);
    final message = await changeBooking(
      context.t,
      () => bookings.propose(widget.booking, _options),
      success: (_) => 'move.proposed',
    );
    if (mounted) {
      setState(() {
        _sending = false;
        // Отказали: время могли занять, показываем свежую подсказку.
        _edited = null;
      });
    }
    if (screen.mounted) showAppMessage(screen, message);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final options = _options;
    if (!_isOpen && widget.booking.can(BookingAction.shift)) {
      return AppButton(
        label: t('move.title'),
        kind: AppButtonKind.secondary,
        onPressed: () => setState(() => _isOpen = true),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Text(
          t(options.isEmpty ? 'move.noOptions' : 'move.offerLabel'),
          style: context.text.caption,
        ),
        for (final option in options)
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Text(t.visitTime(option), style: context.text.label),
              ),
              AppIconButton(
                icon: AppIcons.edit,
                label: t('move.change', {'time': t.visitTime(option)}),
                kind: AppIconButtonKind.muted,
                onPressed: () => _pick(option),
              ),
              AppIconButton(
                icon: AppIcons.close,
                label: t('move.remove', {'time': t.visitTime(option)}),
                kind: AppIconButtonKind.muted,
                onPressed: () => _remove(option),
              ),
            ],
          ),
        if (options.length < MoveOffer.maxOptions)
          AppButton(
            label: t('move.addOption'),
            kind: AppButtonKind.secondary,
            onPressed: _pick,
          ),
        AppButton(
          label: t('move.propose'),
          loading: _sending,
          onPressed: options.isEmpty ? null : _send,
        ),
      ],
    );
  }
}
