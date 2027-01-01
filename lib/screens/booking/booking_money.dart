import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/money_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/payment.dart';
import '../../ui_kit/ui_kit.dart';

/// Деньги за всю запись одним счётом: работа, материалы, проезд и итог,
/// у мастера ещё комиссия и сколько он получит. Сверху, где деньги сейчас.
///
/// Нужна, когда мастер уже пришёл. До этого есть только проезд, и о нём
/// договариваются в `BookingTravel`.
class BookingMoney extends StatelessWidget {
  const BookingMoney(this.booking, {super.key});

  final Booking booking;

  /// Показывать нечего.
  static bool isEmpty(Booking booking) =>
      booking.bill == null ||
      // Закончили и заплатить уже нельзя: об этом тоже нужно сказать.
      booking.status == BookingStatus.working && moneyTotal(booking) == null;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final state = t.moneyState(booking);
    final money = moneyTotal(booking);
    final payments = [?booking.bill?.payment, ?booking.travel?.payment];
    final isReturning = payments.any(
      (payment) => payment.status == PaymentStatus.refunding,
    );
    final agreed = booking.estimates?.agreed;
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
              Text(t('money.title'), style: context.text.name),
              if (payments.any((payment) => payment.isTest))
                AppStatusLabel(t('travel.test'), tone: AppStatusTone.waiting),
            ],
          ),
          if (state != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xxs,
              children: [
                Text(
                  state.title,
                  style: state.isBad
                      ? context.text.label.copyWith(
                          color: context.colors.danger,
                        )
                      : context.text.label,
                ),
                for (final hint in state.hints)
                  Text(hint, style: context.text.body),
              ],
            ),
          if (money != null) ...[
            if (money.labor case final labor?)
              AppAmountRow(
                label: t('money.labor'),
                hint: agreed == null ? null : t.workHint(agreed.minutes, null),
                value: t.sum(labor),
              ),
            if (money.materials > 0)
              AppAmountRow(
                label: t('money.materials'),
                hint: booking.toMe ? t('money.noFee') : null,
                value: t.sum(money.materials),
              ),
            if (money.travel case final travel?)
              AppAmountRow(
                label: t('travel.title'),
                hint: t('travel.${booking.travel!.payment!.status.name}Short'),
                value: t.sum(travel),
              ),
            if (money.returned > 0)
              AppAmountRow(
                label: t(isReturning ? 'money.returning' : 'money.returned'),
                value: '−${t.sum(money.returned)}',
              ),
            AppAmountRow(
              label: t('money.total'),
              value: t.sum(money.total),
              isTotal: true,
            ),
            if (money.fee case final fee?)
              AppAmountRow(
                label: t('money.fee'),
                value: fee == 0 ? t.sum(0) : '−${t.sum(fee)}',
              ),
            if (money.payout case final payout?)
              AppAmountRow(label: t('money.payout'), value: t.sum(payout)),
          ],
        ],
      ),
    );
  }
}
