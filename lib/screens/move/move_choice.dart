import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_answer.dart';

/// Какое время предложил мастер. Клиент выбирает одно и соглашается,
/// мастер здесь только видит, что отправил.
class MoveChoice extends StatefulWidget {
  const MoveChoice(this.booking, {super.key});

  final Booking booking;

  @override
  State<MoveChoice> createState() => _MoveChoiceState();
}

class _MoveChoiceState extends State<MoveChoice> {
  int? _picked;
  bool _sending = false;

  /// Выбранный вариант, если он ещё свободен. Остался один: он и выбран.
  MoveOption? get _option {
    final free = widget.booking.move!.free;
    if (free.length == 1) return free.single;
    return free.where((option) => option.id == _picked).firstOrNull;
  }

  Future<void> _take(MoveOption option) async {
    if (_sending) return;
    final t = context.t;
    final booking = widget.booking;
    final screen = Navigator.of(context).context;
    if (booking.agreedPrice case final price?) {
      final agreed = await showAppConfirm(
        context,
        title: t('travel.payTitle', {'price': t.sum(price)}),
        text: t('travel.payText'),
        confirmLabel: t('travel.pay', {'price': t.sum(price)}),
        cancelLabel: t('common.back'),
        isDanger: false,
      );
      if (!agreed || !mounted) return;
    }
    setState(() => _sending = true);
    final message = await changeBooking(
      t,
      () => bookings.take(booking, option),
      success: (changed) => switch (changed.travel?.payment) {
        null when changed.isWaiting => 'move.takenDeal',
        null => 'move.taken',
        _ => travelAgreedMessage(changed),
      },
    );
    if (mounted) setState(() => _sending = false);
    if (screen.mounted) showAppMessage(screen, message, buttonRows: 2);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final booking = widget.booking;
    final move = booking.move!;
    final canTake = booking.can(BookingAction.take);
    final selected = canTake ? _option : null;
    final price = booking.agreedPrice;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Text(
            t(booking.toMe ? 'move.offeredToMe' : 'move.offeredMine'),
            style: context.text.name,
          ),
          for (final option in move.options)
            _OptionRow(
              option: option,
              selected: option.id == selected?.id,
              onTap: canTake && option.isFree
                  ? () => setState(() => _picked = option.id)
                  : null,
            ),
          if (!booking.toMe && move.free.isEmpty)
            Text(t('move.allTaken'), style: context.text.body),
          if (canTake)
            AppButton(
              label: price == null
                  ? t('move.take')
                  : t('travel.pay', {'price': t.sum(price)}),
              loading: _sending,
              onPressed: selected == null ? null : () => _take(selected),
            ),
        ],
      ),
    );
  }
}

/// Один вариант: день, часы и примерный час приезда. Занятый красный.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final MoveOption option;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final colors = context.colors;
    final arrive = option.arriveAt;
    final ink = option.isFree ? colors.ink : colors.onBusy;
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: Material(
        color: !option.isFree
            ? colors.busy
            : selected
            ? colors.primarySoft
            : colors.background,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: BorderSide(
            width: 2,
            color: selected ? colors.primary : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.control),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.timeRange(option.starts, option.ends),
                        style: context.text.label.copyWith(color: ink),
                      ),
                      if (!option.isFree)
                        Text(
                          t('common.busy'),
                          style: context.text.caption.copyWith(color: ink),
                        )
                      else if (arrive != null)
                        Text(
                          t('visit.about', {'time': t.tashkentTime(arrive)}),
                          style: context.text.caption.copyWith(
                            color: selected ? colors.ink : null,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onTap != null) _mark(colors),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Кружок справа: видно, что вариант выбирают, и какой выбран.
  Widget _mark(AppColors colors) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: selected ? colors.primary : colors.surface,
      border: Border.all(
        width: 2,
        color: selected ? colors.primary : colors.switchOff,
      ),
      shape: BoxShape.circle,
    ),
    child: selected
        ? AppIcon(AppIcons.check, size: 14, color: colors.onPrimary)
        : null,
  );
}
