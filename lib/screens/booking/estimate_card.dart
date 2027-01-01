import 'package:flutter/material.dart';

import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/money_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/estimate.dart';
import '../../models/payment.dart';
import '../../ui_kit/ui_kit.dart';

/// Смета или дополнение: что сделают, сколько стоит, когда и чего ждём.
/// Кнопки к ней внизу экрана: `workActions`.
class EstimateCard extends StatelessWidget {
  const EstimateCard(this.booking, this.estimate, {super.key});

  final Booking booking;
  final Estimate estimate;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final toMe = booking.toMe;
    final isOpen = booking.estimates?.openId == estimate.id;
    final isApproved = estimate.status == EstimateStatus.approved;
    final previous = isOpen && estimate.version > 1
        ? booking.estimates!.history
              .where(
                (item) =>
                    item.isMain == estimate.isMain &&
                    item.version == estimate.version - 1,
              )
              .lastOrNull
        : null;
    final (fee, payout) = (estimate.fee, estimate.payout);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xxs,
            children: [
              Text(
                [
                  t(estimate.isMain ? 'estimate.title' : 'estimate.extra'),
                  if (isOpen && estimate.version > 1)
                    t('estimate.version', {'number': estimate.version}),
                ].join('. '),
                style: context.text.name,
              ),
              AppStatusLabel(
                t.estimateStatus(estimate),
                tone: isOpen
                    ? AppStatusTone.waiting
                    : isApproved
                    ? AppStatusTone.good
                    : AppStatusTone.neutral,
              ),
            ],
          ),
          if (isOpen) ..._state(context),
          if (estimate.works.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xxs,
              children: [
                for (final (index, work) in estimate.works.indexed)
                  Text('${index + 1}. $work', style: context.text.body),
              ],
            ),
          if (estimate.note.isNotEmpty)
            Text(estimate.note, style: context.text.caption),
          if (estimate.times.isNotEmpty && (isOpen || isApproved))
            EstimateTimes([
              for (final time in estimate.times) (time.starts, time.ends),
            ]),
          AppAmountRow(
            label: t('money.labor'),
            hint: t.workHint(estimate.minutes, estimate.hourPrice),
            value: t.sum(estimate.labor),
          ),
          if (estimate.materials > 0)
            AppAmountRow(
              label: t('money.materials'),
              hint: toMe ? t('money.noFee') : null,
              value: t.sum(estimate.materials),
            ),
          AppAmountRow(
            label: t('money.total'),
            hint: previous == null
                ? null
                : t('estimate.previous', {'price': t.sum(previous.total)}),
            value: t.sum(estimate.total),
            isTotal: true,
          ),
          if (isOpen && fee != null && payout != null) ...[
            AppAmountRow(label: t('money.fee'), value: '−${t.sum(fee)}'),
            AppAmountRow(label: t('money.payout'), value: t.sum(payout)),
          ],
        ],
      ),
    );
  }

  /// Чего ждём, пока обсуждают: ответа, новой версии или денег.
  List<Widget> _state(BuildContext context) {
    final t = context.t;
    final toMe = booking.toMe;
    final side = toMe ? 'ToMe' : 'Mine';
    final isMasterTurn = booking.estimates?.masterTurn ?? false;
    final isTimeLost = estimate.isTimeOk == false;
    final answerBy = estimate.answerBy;
    final body = context.text.body;
    if (estimate.isPaying) {
      return [
        Text(t('travel.charging'), style: context.text.label),
        Text(t('money.chargingHint'), style: body),
      ];
    }
    return [
      if (estimate.payment?.status == PaymentStatus.failed)
        AppNotice(
          title: t('travel.failed'),
          text: t('travel.failed$side'),
          tone: AppStatusTone.bad,
        ),
      if (isTimeLost)
        AppNotice(title: t('estimate.timeLost$side'))
      else if (estimate.status == EstimateStatus.change)
        AppNotice(
          title: t('estimate.change$side'),
          text: estimate.answer.isEmpty ? null : estimate.answer,
        ),
      if (answerBy != null)
        Text(
          t(
            isMasterTurn
                ? 'estimate.changeUntil$side'
                : toMe
                ? 'estimate.waitClient'
                : estimate.isMain
                ? 'estimate.answerBy'
                : 'estimate.extraAnswerBy',
            {'time': t.deadline(answerBy)},
          ),
          style: body,
        ),
      if (toMe && booking.estimates!.versionsLeft > 0)
        Text(
          t('estimate.versionsLeft', {
            'count': booking.estimates!.versionsLeft,
          }),
          style: context.text.caption,
        ),
    ];
  }
}

/// Сметы ещё нет: мастеру зачем она, клиенту почему с него ничего не спишут.
class EstimateIntro extends StatelessWidget {
  const EstimateIntro(this.booking, {super.key});

  final Booking booking;

  /// Пора составить смету, а её ещё нет.
  static bool isNeeded(Booking booking) =>
      booking.isBeforeEstimate &&
      (!booking.toMe || booking.can(BookingAction.estimate));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Text(t('estimate.title'), style: context.text.name),
          Text(
            t(booking.toMe ? 'estimate.createHint' : 'estimate.waitMine'),
            style: context.text.body,
          ),
        ],
      ),
    );
  }
}

/// Когда мастер будет работать, по строке на каждый отрезок.
class EstimateTimes extends StatelessWidget {
  const EstimateTimes(this.times, {super.key});

  final List<(DateTime, DateTime)> times;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('estimate.when'), style: context.text.small),
        for (final (starts, ends) in times)
          Text(t.workRange(starts, ends), style: context.text.body),
      ],
    );
  }
}
