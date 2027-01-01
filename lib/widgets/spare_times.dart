import 'package:flutter/material.dart';

import '../data/bookings.dart';
import '../l10n/booking_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/booking.dart';
import '../models/schedule.dart';
import '../ui_kit/ui_kit.dart';
import 'accept_form.dart';
import 'booking_answer.dart';
import 'time_option.dart';

/// Запасные времена списком, у каждого крестик: форма заявки и их выбор.
class SpareList extends StatelessWidget {
  const SpareList({super.key, required this.windows, required this.onRemove});

  /// День и час начала окна, по порядку.
  final List<(DateTime, int)> windows;
  final ValueChanged<(DateTime, int)> onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xxs,
      children: [
        for (final window in windows)
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Text(_label(t, window), style: context.text.label),
              ),
              AppIconButton(
                icon: AppIcons.close,
                label: t('move.remove', {'time': _label(t, window)}),
                kind: AppIconButtonKind.muted,
                onPressed: () => onRemove(window),
              ),
            ],
          ),
      ],
    );
  }

  static String _label(Translations t, (DateTime, int) window) {
    final (day, hour) = window;
    return t.timeRange(windowStart(day, hour), windowStart(day, hour + 3));
  }
}

/// Мастер одним нажатием переносит заявку на время, которое клиент отметил
/// сам. Ближайшее подставлено, остальные рядом. Клиента больше не спрашиваем.
class SpareShift extends StatefulWidget {
  const SpareShift(this.booking, {super.key, this.compact = false});

  final Booking booking;

  /// Только кнопка с ближайшим временем: для карточки в списке.
  final bool compact;

  @override
  State<SpareShift> createState() => _SpareShiftState();
}

class _SpareShiftState extends State<SpareShift> {
  DateTime? _picked;
  bool _sending = false;

  Future<void> _shift(SpareTime spare, {bool exact = false}) async {
    if (_sending) return;
    final t = context.t;
    final booking = widget.booking;
    final screen = Navigator.of(context).context;
    final (day, hour) = spare.window;
    var visit = VisitTime(day: day, hours: [hour]);
    if (exact) {
      final chosen = await showShiftForm(context, booking, visit);
      if (chosen == null || !mounted) return;
      visit = chosen;
    }
    setState(() => _sending = true);
    final message = await changeBooking(
      t,
      () => bookings.shift(booking, visit),
      success: shiftedMessage,
    );
    if (mounted) setState(() => _sending = false);
    if (screen.mounted) showAppMessage(screen, message, buttonRows: 2);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final booking = widget.booking;
    final free = booking.freeSpares;
    // Выбранное могли занять: снова ближайшее.
    final spare =
        free.where((spare) => spare.starts == _picked).firstOrNull ??
        booking.bestSpare;
    if (spare == null) return const SizedBox.shrink();
    final price = booking.agreedPrice ?? booking.clientPrice;
    final button = AppButton(
      label: t('spare.shiftTo', {
        'time': t.timeRange(spare.starts, spare.ends, inside: true),
      }),
      loading: _sending,
      onPressed: () => _shift(spare),
    );
    if (widget.compact) return button;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Text(t('spare.toMe'), style: context.text.name),
        Text(t('spare.shiftHint'), style: context.text.body),
        if (free.length > 1)
          for (final other in free)
            TimeOptionRow(
              starts: other.starts,
              ends: other.ends,
              selected: other == spare,
              onTap: () => setState(() => _picked = other.starts),
            ),
        if (price != null && price > 0)
          Text(
            t('travel.acceptText', {'price': t.sum(price)}),
            style: context.text.body,
          ),
        button,
        AppButton(
          label: t('spare.exact'),
          kind: AppButtonKind.secondary,
          onPressed: _sending ? null : () => _shift(spare, exact: true),
        ),
      ],
    );
  }
}

/// Ключ сообщения после переноса. О проезде могли ещё не договориться.
String shiftedMessage(Booking changed) => switch (changed.travel?.payment) {
  null when changed.isWaiting => 'move.takenDeal',
  null => 'spare.shifted',
  // Проезд оплачен раньше, записывать заново нечего.
  _ when changed.movedFrom != null => 'spare.shifted',
  _ => travelAgreedMessage(changed),
};

/// Запасные времена на экране записи. Клиент видит их и меняет, мастер
/// только видит: берёт он их там, где принимает и переносит.
class SparesCard extends StatelessWidget {
  const SparesCard(this.booking, {super.key, required this.onEdit});

  final Booking booking;
  final VoidCallback onEdit;

  /// Показывать нечего.
  static bool isEmpty(Booking booking) => booking.toMe
      // В переносе они уже есть в [SpareShift].
      ? booking.freeSpares.isEmpty || booking.can(BookingAction.shift)
      : booking.freeSpares.isEmpty && !booking.can(BookingAction.spare);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final canEdit = booking.can(BookingAction.spare);
    final free = booking.freeSpares;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Text(
            t(
              booking.toMe
                  ? 'spare.toMe'
                  : free.isEmpty
                  ? 'spare.can'
                  : 'spare.mine',
            ),
            style: context.text.name,
          ),
          for (final spare in free)
            Text(
              t.timeRange(spare.starts, spare.ends),
              style: context.text.label,
            ),
          if (!booking.toMe && (free.isEmpty || !canEdit))
            Text(
              t(canEdit ? 'spare.canHint' : 'spare.mayShift'),
              style: context.text.caption,
            ),
          if (canEdit)
            AppButton(
              label: t(free.isEmpty ? 'spare.add' : 'spare.edit'),
              kind: AppButtonKind.secondary,
              onPressed: onEdit,
            ),
        ],
      ),
    );
  }
}
