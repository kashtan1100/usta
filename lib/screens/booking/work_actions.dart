import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/money_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/estimate.dart';
import '../../models/payment.dart';
import '../../ui_kit/ui_kit.dart';
import '../dispute/dispute_screen.dart';
import '../estimate/estimate_screen.dart';
import 'price_form.dart';

/// Кнопка внизу записи.
typedef WorkAction = ({
  BookingAction action,
  String label,
  VoidCallback onPressed,
  bool isMain,
});

/// Отправляет действие и говорит, что получилось.
typedef SendAction = Future<void> Function(
  BookingAction action,
  Future<Booking> Function(Booking booking) change,
  String Function(Booking changed) success,
);

/// Кнопки, когда мастер уже на месте или закончил: смета, оплата, приёмка.
/// Главная первой. Какие возможны, решает сервер: `booking.can(...)`.
///
/// Сумма и версия в вопросе и в запросе одни и те же. Пока человек читает,
/// смету могли заменить: тогда сервер откажет, и ничего не спишется.
List<WorkAction> workActions(
  BuildContext context,
  Booking booking,
  SendAction send,
) {
  final t = context.t;
  final toMe = booking.toMe;
  final bill = booking.bill;
  final price = bill?.price;
  final estimates = booking.estimates;
  final open = estimates?.open;
  final isMasterTurn = estimates?.masterTurn ?? false;
  final isHeld = bill?.payment?.status == PaymentStatus.paid;

  Future<bool> ask(
    String title,
    String text,
    String label, {
    bool isDanger = false,
  }) => showAppConfirm(
    context,
    title: title,
    text: text,
    confirmLabel: label,
    cancelLabel: t('common.back'),
    isDanger: isDanger,
  );

  void push(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> agree(Estimate estimate) async {
    final total = t.sum(estimate.total);
    if (await ask(
      t('estimate.payTitle', {'price': total}),
      t('estimate.payText'),
      t('travel.pay', {'price': total}),
    )) {
      await send(
        BookingAction.estimateAccept,
        (booking) => bookings.acceptEstimate(booking, estimate),
        (changed) => estimatePaidMessage(changed, estimate.id),
      );
    }
  }

  Future<void> decline(Estimate estimate) async {
    final isTravelPaid =
        booking.travel?.payment?.status == PaymentStatus.released;
    if (await ask(
      t(
        estimate.isMain
            ? 'estimate.declineTitle'
            : 'estimate.declineExtraTitle',
      ),
      [
        t(
          estimate.isMain
              ? 'estimate.declineText'
              : 'estimate.declineExtraText',
        ),
        if (estimate.isMain && isTravelPaid) t('estimate.declineTravel'),
      ].join('. '),
      t('estimate.decline'),
      isDanger: true,
    )) {
      await send(
        BookingAction.estimateDecline,
        (booking) => bookings.declineEstimate(booking, estimate),
        (_) => estimate.isMain ? 'estimate.declined' : 'estimate.extraDeclined',
      );
    }
  }

  Future<void> pay(int price) async {
    if (await ask(
      t('money.payTitle', {'price': t.sum(price)}),
      t('money.payText'),
      t('travel.pay', {'price': t.sum(price)}),
    )) {
      await send(
        BookingAction.workPay,
        (booking) => bookings.workPay(booking, price),
        workPaidMessage,
      );
    }
  }

  Future<void> take(int price) async {
    final seen = booking;
    if (await ask(
      t('money.takeTitle', {'price': t.sum(price)}),
      t('money.takeText', {'price': t.sum(price)}),
      t('travel.accept', {'price': t.sum(price)}),
    )) {
      await send(
        BookingAction.workAccept,
        // Та цена, что была на экране, а не самая новая.
        (_) => bookings.workAccept(seen),
        workPaidMessage,
      );
    }
  }

  Future<void> acceptWork() async {
    if (await ask(
      t('money.acceptTitle'),
      t('money.acceptText', {'price': t.sum(bill?.payment?.amount ?? 0)}),
      t('money.accept'),
    )) {
      await send(
        BookingAction.acceptWork,
        bookings.acceptWork,
        (_) => 'money.accepted',
      );
    }
  }

  Future<void> finish() async {
    final isAccepting = !toMe && isHeld;
    if (await ask(
      t(isAccepting ? 'money.acceptTitle' : 'booking.finishTitle'),
      isAccepting
          ? t('booking.finishAccept', {'price': t.sum(bill!.payment!.amount)})
          : [
              t(
                !toMe
                    ? 'booking.finishMine'
                    : isHeld
                    ? 'booking.finishWait'
                    : open != null
                    ? 'booking.finishOpen'
                    : 'booking.finishNoPrice',
              ),
              // Кода не было, а проезд оплачен: он достанется мастеру.
              if (!toMe &&
                  booking.travel?.payment?.status == PaymentStatus.paid)
                t('travel.finishKeep'),
            ].join('. '),
      t(isAccepting ? 'money.accept' : 'booking.finish'),
    )) {
      await send(
        BookingAction.finish,
        bookings.finish,
        (_) => isAccepting ? 'money.accepted' : 'booking.finished',
      );
    }
  }

  WorkAction? item(
    BookingAction action,
    String label,
    VoidCallback onPressed, {
    bool main = false,
  }) => !booking.can(action)
      ? null
      : (action: action, label: label, onPressed: onPressed, isMain: main);

  final isOwn = booking.can(BookingAction.workOwn);
  final all = <WorkAction>[
    if (open != null) ...[
      ?item(
        BookingAction.estimateAccept,
        t('estimate.agree', {'price': t.sum(open.total)}),
        () => agree(open),
        main: !isMasterTurn,
      ),
      ?item(
        BookingAction.estimateChange,
        t('estimate.ask'),
        () => showAskChange(context, booking, open),
      ),
      ?item(
        BookingAction.estimateDecline,
        t('estimate.decline'),
        () => decline(open),
      ),
    ],
    ?item(
      BookingAction.estimate,
      t(open == null ? 'estimate.create' : 'estimate.edit'),
      () => push(EstimateScreen(booking)),
      main: open == null || isMasterTurn,
    ),
    ?item(BookingAction.acceptWork, t('money.accept'), acceptWork, main: true),
    if (price != null) ...[
      ?item(
        BookingAction.workAccept,
        t('travel.accept', {'price': t.sum(price)}),
        () => take(price),
        main: true,
      ),
      if (!isOwn)
        ?item(
          BookingAction.workPay,
          t('travel.pay', {'price': t.sum(price)}),
          () => pay(price),
          main: true,
        ),
    ],
    ?item(
      BookingAction.workOwn,
      t('money.payOwn'),
      () => showPriceForm(context, booking),
      main: true,
    ),
    ?item(
      BookingAction.workOffer,
      t(
        !toMe
            ? 'money.ownAmount'
            : price == null
            ? 'travel.offer'
            : bill?.byMaster ?? false
            ? 'money.editPrice'
            : 'travel.offerOwn',
      ),
      () => showPriceForm(context, booking),
      main: toMe && price == null,
    ),
    ?item(
      BookingAction.extra,
      t(open == null ? 'estimate.addExtra' : 'estimate.editExtra'),
      () => push(EstimateScreen(booking)),
      main: open != null && isMasterTurn,
    ),
    ?item(
      BookingAction.workProblem,
      t('money.problem'),
      () => push(DisputeScreen.work(booking)),
    ),
    ?item(
      BookingAction.finish,
      t(!toMe && isHeld ? 'money.accept' : 'booking.finish'),
      finish,
      main: isHeld && open == null,
    ),
  ];
  return [
    ...all.where((item) => item.isMain),
    ...all.where((item) => !item.isMain),
  ];
}

/// Клиент пишет, что изменить в смете. Сама отправляет.
Future<void> showAskChange(
  BuildContext context,
  Booking booking,
  Estimate estimate,
) async {
  final screen = Navigator.of(context).context;
  final message = await showAppSheet<String>(
    context,
    title: context.t('estimate.ask'),
    builder: (_) => _AskForm(booking, estimate),
  );
  if (message != null && screen.mounted) {
    showAppMessage(screen, message, buttonRows: 2);
  }
}

class _AskForm extends StatefulWidget {
  const _AskForm(this.booking, this.estimate);

  final Booking booking;
  final Estimate estimate;

  @override
  State<_AskForm> createState() => _AskFormState();
}

class _AskFormState extends State<_AskForm> {
  final _comment = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final t = context.t;
    final comment = _comment.text.trim();
    if (comment.isEmpty) {
      setState(() => _error = t('estimate.askError'));
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final navigator = Navigator.of(context);
    setState(() => _sending = true);
    try {
      await bookings.changeEstimate(widget.booking, widget.estimate, comment);
      if (mounted) navigator.pop(t('estimate.asked'));
    } on ApiException catch (error) {
      final canRetry = const {
        ApiException.offline,
        ApiException.server,
      }.contains(error.code);
      if (!canRetry) await bookings.load();
      if (!mounted) return;
      if (!canRetry) {
        navigator.pop(t.error(error));
        return;
      }
      setState(() {
        _sending = false;
        _error = t.error(error);
      });
    }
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
          errorText: _error,
          maxLines: 3,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        AppButton(
          label: t('estimate.askSend'),
          loading: _sending,
          onPressed: _send,
        ),
      ],
    );
  }
}
