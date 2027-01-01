import 'package:flutter/material.dart';

import '../data/bookings.dart';
import '../l10n/booking_labels.dart';
import '../l10n/reliability_labels.dart';
import '../l10n/translations.dart';
import '../models/booking.dart';
import '../ui_kit/ui_kit.dart';
import 'live_bookings.dart';

/// Что мастер выбрал вместо отказа или сам отказ.
enum DeclineAnswer {
  decline,

  /// Принять на время, которое клиент отметил сам.
  spare,

  /// Назвать цену за проезд.
  offer,

  /// Закрыть день в расписании и предложить другое время.
  schedule,
}

/// Перед отказом: чем он кончится именно сейчас и что можно сделать вместо
/// него. null: передумал.
Future<DeclineAnswer?> showDeclineForm(BuildContext context, Booking booking) =>
    showAppSheet<DeclineAnswer>(
      context,
      title: context.t('booking.declineTitle'),
      builder: (_) => _DeclineForm(booking),
    );

class _DeclineForm extends StatelessWidget {
  const _DeclineForm(this.booking);

  final Booking booking;

  /// Последствия зависят от остальных заявок, поэтому, пока человек читает,
  /// держим запись свежей.
  @override
  Widget build(BuildContext context) => LiveBookings(
    child: ListenableBuilder(
      listenable: bookings,
      builder: (context, _) =>
          _content(context, bookings.byId(booking.id) ?? booking),
    ),
  );

  Widget _content(BuildContext context, Booking booking) {
    final t = context.t;
    void answer(DeclineAnswer? value) => Navigator.of(context).pop(value);
    final canDecline = booking.can(BookingAction.decline);
    final ways = canDecline ? _ways(t, booking) : const <_Way>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        Text(
          '${t.clientName(booking)}. ${t.bookingWhen(booking)}',
          style: context.text.body,
        ),
        if (canDecline)
          ..._result(context, booking)
        else
          Text(t('error.bookingChanged'), style: context.text.body),
        if (ways.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              Text(t('reliability.instead'), style: context.text.name),
              for (final way in ways)
                AppCard(
                  onTap: () => answer(way.answer),
                  child: AppListRow(
                    leading: AppIcon(
                      way.icon,
                      color: context.colors.textSecondary,
                    ),
                    title: t(way.title),
                    subtitle: t(way.hint),
                    trailing: AppIcon(
                      AppIcons.next,
                      size: 20,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        if (canDecline)
          AppButton(
            label: t('booking.decline'),
            kind: AppButtonKind.danger,
            onPressed: () => answer(DeclineAnswer.decline),
          ),
        AppButton(
          label: t('common.back'),
          kind: AppButtonKind.secondary,
          onPressed: () => answer(null),
        ),
      ],
    );
  }

  List<Widget> _result(BuildContext context, Booking booking) {
    final t = context.t;
    final cost = booking.decline;
    final effect = cost == null ? null : t.declineEffect(cost);
    final text = [
      t('booking.declineText'),
      if (cost != null && cost.cost == 0)
        t(
          booking.isMoving && booking.move?.reason == MoveReason.taken
              ? 'reliability.freeTaken'
              : 'reliability.noEffect',
        )
      else if (cost != null && effect == null)
        t('reliability.counted'),
      if (cost != null && cost.cost > 0 && booking.isDeal)
        t('reliability.farLess'),
    ].join('. ');
    return [
      if (effect != null)
        AppNotice(
          title: effect,
          text: switch (cost!.pauseDays) {
            null => null,
            _ => t('reliability.pauseKeeps'),
          },
        ),
      Text(text, style: context.text.body),
      // Предложить другое время можно на этом же экране, кнопка не нужна.
      if (booking.isMoving)
        Text(t('reliability.moveInstead'), style: context.text.body),
    ];
  }

  static List<_Way> _ways(Translations t, Booking booking) => [
    if (booking.isWaiting) ...[
      if (booking.can(BookingAction.offer))
        (
          answer: DeclineAnswer.offer,
          icon: AppIcons.route,
          title: 'travel.offer',
          hint: 'reliability.offerHint',
        ),
      if (booking.can(BookingAction.accept) && booking.freeSpares.isNotEmpty)
        (
          answer: DeclineAnswer.spare,
          icon: AppIcons.move,
          title: 'reliability.spare',
          hint: 'reliability.spareHint',
        )
      else
        (
          answer: DeclineAnswer.schedule,
          icon: AppIcons.calendar,
          title: 'reliability.schedule',
          hint: 'reliability.scheduleHint',
        ),
    ],
  ];
}

typedef _Way = ({
  DeclineAnswer answer,
  AppIcons icon,
  String title,
  String hint,
});
