import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../data/money.dart';
import '../../data/paged.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/earnings.dart';
import '../../models/payment.dart';
import '../../models/schedule.dart';
import '../../models/support.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/support_card.dart';
import '../booking/booking_screen.dart';

/// Доход вошедшего мастера: сколько уже его, сколько ждёт и за какие записи.
/// Макета нет. Вывести деньги пока нельзя, и экран говорит это прямо.
class IncomeScreen extends StatefulWidget {
  const IncomeScreen({super.key});

  @override
  State<IncomeScreen> createState() => _IncomeScreenState();
}

class _IncomeScreenState extends State<IncomeScreen> {
  /// null, пока сервер не ответил.
  Earnings? _total;
  late final _items = PagedList<EarningItem>(
    (before) => loadEarnings(
      before,
      onTotal: (total) {
        if (mounted) setState(() => _total = total);
      },
    ),
  );
  bool _opening = false;

  @override
  void dispose() {
    _items.dispose();
    super.dispose();
  }

  Future<void> _open(EarningItem item) async {
    if (_opening) return;
    _opening = true;
    try {
      final booking = await bookings.find(item.bookingId);
      if (!mounted) return;
      await openScreen(context, BookingScreen(booking));
      if (mounted) await _items.restart();
    } on ApiException catch (error) {
      if (mounted) showAppMessage(context, context.t.error(error));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final total = _total;
    return AppPage(
      title: t('income.title'),
      children: [
        if (total != null) ...[
          AppGrid(
            minItemWidth: 260,
            gap: AppSpacing.lg,
            rowGap: AppSpacing.lg,
            children: [
              _sum('income.earned', total.earned),
              _sum('income.waiting', total.waiting, hint: 'income.waitingHint'),
            ],
          ),
          if (!total.canWithdraw)
            ListenableBuilder(
              listenable: _items,
              builder: (context, _) => AppNotice(
                title: t('income.noWithdraw'),
                text: t(
                  _items.items.any(
                        (item) =>
                            (item.work?.isTest ?? false) ||
                            (item.travel?.isTest ?? false),
                      )
                      ? 'income.noWithdrawHint'
                      : 'income.noWithdrawReal',
                ),
              ),
            ),
        ],
        const AskSupportCard(topic: SupportTopic.payment, toMe: true),
        AppSection(
          title: t('income.list'),
          child: PagedView(
            list: _items,
            itemBuilder: _item,
            minItemWidth: AppWidth.form,
            empty: AppEmpty(
              icon: AppIcons.wallet,
              title: t('income.empty'),
              hint: t('income.emptyHint'),
            ),
          ),
        ),
      ],
    );
  }

  /// Крупно то, что останется мастеру, под ним, из чего оно вышло.
  Widget _sum(String title, MoneySum sum, {String? hint}) {
    final t = context.t;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t(title), style: context.text.caption),
              Text(t.sum(sum.payout), style: context.text.title),
            ],
          ),
          if (hint != null && sum.amount > 0)
            Text(t(hint), style: context.text.body),
          if (sum.labor > 0)
            AppAmountRow(label: t('money.labor'), value: t.sum(sum.labor)),
          if (sum.materials > 0)
            AppAmountRow(
              label: t('money.materials'),
              hint: t('money.noFee'),
              value: t.sum(sum.materials),
            ),
          if (sum.travel > 0)
            AppAmountRow(label: t('travel.title'), value: t.sum(sum.travel)),
          if (sum.fee > 0)
            AppAmountRow(
              label: t('income.fee', {'percent': t.percent(_total!.feeBps)}),
              value: '−${t.sum(sum.fee)}',
            ),
        ],
      ),
    );
  }

  Widget _item(EarningItem item) {
    final t = context.t;
    final payments = [?item.work, ?item.travel];
    final payout = payments.fold(0, (sum, one) => sum + (one.payout ?? 0));
    final isReturned =
        payout == 0 &&
        payments.any(
          (payment) =>
              payment.status == PaymentStatus.refunded ||
              payment.status == PaymentStatus.refunding,
        );
    final until = item.waitUntil;
    final state = switch (item.wait) {
      EarningWait.visit => t('income.waitVisit'),
      EarningWait.dispute => t('income.waitDispute'),
      EarningWait.working => t('income.waitWorking'),
      EarningWait.acceptance when until != null => t(
        'income.waitAcceptanceUntil',
        {'time': t.deadline(until)},
      ),
      EarningWait.acceptance => t('income.waitAcceptance'),
      EarningWait.problem => t('income.waitProblem'),
      null => t(isReturned ? 'income.returned' : 'income.done'),
    };
    return AppCard(
      onTap: () => _open(item),
      child: AppListRow(
        title: item.clientName.isEmpty ? t('booking.client') : item.clientName,
        subtitle: [
          t.date(toTashkent(item.starts), now: toTashkent(DateTime.now())),
          state,
        ].join(', '),
        trailing: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: Text(
            t.sum(payout),
            textAlign: TextAlign.end,
            style: context.text.label.copyWith(
              color: item.wait == null && !isReturned
                  ? context.colors.onPrimarySoft
                  : context.colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
