import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../l10n/formats.dart';
import '../../l10n/money_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/estimate.dart';
import '../../models/payment.dart';
import '../../ui_kit/ui_kit.dart';
import '../dispute/dispute_screen.dart';
import '../estimate/estimate_screen.dart';
import 'ask_change_form.dart';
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
) => _WorkActions(context, booking, send).all();

class _WorkActions {
  _WorkActions(this.context, this.booking, this.send);

  final BuildContext context;
  final Booking booking;
  final SendAction send;

  late final t = context.t;
  late final toMe = booking.toMe;
  late final bill = booking.bill;
  late final price = bill?.price;

  /// Смета или дополнение, которые сейчас обсуждают.
  late final open = booking.estimates?.open;
  late final isMasterTurn = booking.estimates?.masterTurn ?? false;

  /// Клиент заплатил, деньги ждут приёмки.
  late final isHeld = bill?.payment?.status == PaymentStatus.paid;

  /// Все возможные сейчас, главные первыми.
  List<WorkAction> all() {
    final actions = [..._estimate(), ..._money(), ..._rest()];
    return [
      ...actions.where((item) => item.isMain),
      ...actions.where((item) => !item.isMain),
    ];
  }

  /// Смета: ответ клиента и правка мастером.
  List<WorkAction> _estimate() => [
    if (open case final open?) ...[
      ?_item(
        BookingAction.estimateAccept,
        t('estimate.agree', {'price': t.sum(open.total)}),
        () => _agree(open),
        main: !isMasterTurn,
      ),
      ?_item(
        BookingAction.estimateChange,
        t('estimate.ask'),
        () => showAskChange(context, booking, open),
      ),
      ?_item(
        BookingAction.estimateDecline,
        t('estimate.decline'),
        () => _decline(open),
      ),
    ],
    ?_item(
      BookingAction.estimate,
      t(open == null ? 'estimate.create' : 'estimate.edit'),
      () => openScreen(context, EstimateScreen(booking)),
      main: open == null || isMasterTurn,
    ),
  ];

  /// Оплата и цена без сметы.
  List<WorkAction> _money() => [
    ?_item(
      BookingAction.acceptWork,
      t('money.accept'),
      _acceptWork,
      main: true,
    ),
    if (price case final price?) ...[
      ?_item(
        BookingAction.workAccept,
        t('travel.accept', {'price': t.sum(price)}),
        () => _take(price),
        main: true,
      ),
      if (!booking.can(BookingAction.workOwn))
        ?_item(
          BookingAction.workPay,
          t('travel.pay', {'price': t.sum(price)}),
          () => _pay(price),
          main: true,
        ),
    ],
    ?_item(
      BookingAction.workOwn,
      t('money.payOwn'),
      () => showPriceForm(context, booking),
      main: true,
    ),
    ?_item(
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
  ];

  /// Дополнение, проблема и конец работы.
  List<WorkAction> _rest() => [
    ?_item(
      BookingAction.extra,
      t(open == null ? 'estimate.addExtra' : 'estimate.editExtra'),
      () => openScreen(context, EstimateScreen(booking)),
      main: open != null && isMasterTurn,
    ),
    ?_item(
      BookingAction.workProblem,
      t('money.problem'),
      () => openScreen(context, DisputeScreen.work(booking)),
    ),
    ?_item(
      BookingAction.finish,
      t(!toMe && isHeld ? 'money.accept' : 'booking.finish'),
      _finish,
      main: isHeld && open == null,
    ),
  ];

  /// Кнопка действия. null, если сервер его сейчас не разрешает.
  WorkAction? _item(
    BookingAction action,
    String label,
    VoidCallback onPressed, {
    bool main = false,
  }) => !booking.can(action)
      ? null
      : (action: action, label: label, onPressed: onPressed, isMain: main);

  /// Клиент согласен со сметой: деньги спишутся сразу.
  Future<void> _agree(Estimate estimate) async {
    final total = t.sum(estimate.total);
    if (await _ask(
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

  /// Клиент отказывается от сметы или дополнения.
  Future<void> _decline(Estimate estimate) async {
    final isTravelPaid =
        booking.travel?.payment?.status == PaymentStatus.released;
    if (await _ask(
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

  /// Клиент платит сумму, которую назвал мастер.
  Future<void> _pay(int price) async {
    if (await _ask(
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

  /// Мастер согласен на сумму клиента.
  Future<void> _take(int price) async {
    final seen = booking;
    if (await _ask(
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

  /// Клиент принимает работу: деньги уйдут мастеру.
  Future<void> _acceptWork() async {
    if (await _ask(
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

  /// Работа закончена. Если она оплачена, клиент этим же её принимает.
  Future<void> _finish() async {
    final isAccepting = !toMe && isHeld;
    if (await _ask(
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

  /// Вопрос перед действием. true: человек согласен.
  Future<bool> _ask(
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
}
