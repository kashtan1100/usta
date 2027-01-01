import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/bookings.dart';
import '../l10n/error_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/booking.dart';
import '../models/travel.dart';
import '../ui_kit/ui_kit.dart';
import 'accept_form.dart';
import 'travel_offer_form.dart';

/// Кнопки заявки, которая ждёт ответа: принять, назвать цену проезда,
/// оплатить, отказать. Какие показать, решает сервер: `booking.can(...)`.
///
/// Пока подбирают другое время, здесь только отказать и отменить: само время
/// в `MoveOffer` и `MoveChoice`.
class BookingAnswer extends StatefulWidget {
  const BookingAnswer(this.booking, {super.key, this.canCancel = false});

  final Booking booking;

  /// Показать клиенту и «Отменить запись». В списке её нет: отменяют
  /// на экране записи.
  final bool canCancel;

  /// Есть ли что показать.
  static bool isEmpty(Booking booking, {bool canCancel = false}) =>
      !(booking.isWaiting || booking.isMoving) ||
      !(booking.isWaiting && booking.needsAnswer ||
          booking.can(BookingAction.decline) ||
          canCancel && booking.can(BookingAction.cancel));

  @override
  State<BookingAnswer> createState() => _BookingAnswerState();
}

class _BookingAnswerState extends State<BookingAnswer> {
  /// Уже спрашиваем: второе нажатие не откроет второй вопрос.
  bool _isAsking = false;

  /// Экран с кнопками. Их самих могут нарисовать заново, пока открыт вопрос:
  /// телефон повернули, окно растянули. Ответ при этом теряться не должен.
  BuildContext get _screen => Navigator.of(context).context;

  /// Спрашивает [confirm], отправляет и говорит, что получилось.
  ///
  /// [change] получает запись такой, какой человек видел её, когда нажал:
  /// пока он читал вопрос, цену могли назвать другую.
  Future<void> _send(
    BookingAction action, {
    required Future<bool> Function(Booking booking)? confirm,
    required Future<Booking> Function(Booking booking) change,
    required String Function(Booking changed) success,
  }) async {
    if (_isAsking || bookings.sending(widget.booking.id) != null) return;
    final t = context.t;
    final booking = widget.booking;
    // Кнопки исчезнут вместе с заявкой, а сообщение нужно и после.
    final screen = _screen;
    if (confirm != null) {
      _isAsking = true;
      final confirmed = await confirm(booking);
      _isAsking = false;
      if (!confirmed) return;
    }
    final message = await changeBooking(
      t,
      () => change(booking),
      success: success,
    );
    if (screen.mounted) {
      showAppMessage(screen, message, buttonRows: booking.isDeal ? 2 : 1);
    }
  }

  Future<bool> _ask({
    required String title,
    required String text,
    required String label,
    bool isDanger = false,
  }) => showAppConfirm(
    _screen,
    title: title,
    text: text,
    confirmLabel: label,
    cancelLabel: context.t('common.back'),
    isDanger: isDanger,
  );

  void _accept() {
    final t = context.t;
    final price = widget.booking.travel?.openPrice;
    if (widget.booking.toMe) {
      final screen = _screen;
      VisitTime? visit;
      _send(
        BookingAction.accept,
        confirm: (booking) async {
          visit = await showAcceptForm(screen, booking);
          return visit != null;
        },
        change: (booking) => bookings.accept(booking, visit),
        success: (changed) => widget.booking.rivals > 0 && !changed.isWaiting
            ? 'move.othersWait'
            : travelAgreedMessage(changed),
      );
      return;
    }
    _send(
      BookingAction.accept,
      confirm: price == null
          ? (_) => _ask(
              title: t('travel.freeTitle'),
              text: t('travel.freeText'),
              label: t('booking.accept'),
            )
          : (_) => _askPayment(price),
      change: bookings.accept,
      success: travelAgreedMessage,
    );
  }

  void _pay() => _send(
    BookingAction.pay,
    confirm: (booking) => _askPayment(booking.travel!.price!),
    change: bookings.pay,
    success: travelAgreedMessage,
  );

  Future<bool> _askPayment(int price) {
    final t = context.t;
    return _ask(
      title: t('travel.payTitle', {'price': t.sum(price)}),
      text: t('travel.payText'),
      label: t('travel.pay', {'price': t.sum(price)}),
    );
  }

  void _decline() {
    final t = context.t;
    _send(
      BookingAction.decline,
      confirm: (_) => _ask(
        title: t('booking.declineTitle'),
        text: t('booking.declineText'),
        label: t('booking.decline'),
        isDanger: true,
      ),
      change: bookings.decline,
      success: (_) => 'booking.declined',
    );
  }

  void _cancel() => _send(
    BookingAction.cancel,
    confirm: (booking) => confirmCancel(_screen, () => booking),
    change: bookings.cancel,
    success: cancelledMessage,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final booking = widget.booking;
    final isDeal = booking.isDeal;
    final price = booking.travel?.openPrice;

    Widget? button(
      BookingAction action,
      String label,
      VoidCallback onPressed, {
      bool main = false,
    }) => !booking.can(action)
        ? null
        : AppButton(
            label: label,
            kind: main ? AppButtonKind.primary : AppButtonKind.secondary,
            loading: bookings.sending(booking.id) == action,
            onPressed: onPressed,
          );

    final decline = button(
      BookingAction.decline,
      t('booking.decline'),
      _decline,
    );
    final cancel = widget.canCancel
        ? button(BookingAction.cancel, t('booking.cancel'), _cancel)
        : null;
    final accept = button(
      BookingAction.accept,
      !isDeal
          ? t('booking.accept')
          : price == null
          ? t('travel.free')
          : t(booking.toMe ? 'travel.accept' : 'travel.pay', {
              'price': t.sum(price),
            }),
      _accept,
      // Цены ещё нет: главное назвать её, а не ехать бесплатно.
      main: price != null || !booking.can(BookingAction.offer),
    );
    final offer = button(
      BookingAction.offer,
      t(price == null ? 'travel.offer' : 'travel.offerOwn'),
      () => showTravelOffer(context, booking),
      main: price == null,
    );
    final pay = button(
      BookingAction.pay,
      t('travel.payAgain'),
      _pay,
      main: true,
    );

    // Обычная заявка: две кнопки рядом, как всегда.
    if (!isDeal) return _row([?decline, ?cancel, ?accept]);
    // Главная на всю ширину: в ней сумма. Без оплаты цену не назвать,
    // тогда остаются две кнопки в ряд.
    final main = pay ?? (price == null ? offer : accept);
    final others = [
      ?decline,
      ?cancel,
      if (main != offer) ?offer,
      if (main != accept) ?accept,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [?main, if (others.isNotEmpty) _row(others)],
    );
  }

  Widget _row(List<Widget> buttons) => Row(
    spacing: AppSpacing.md,
    children: [for (final button in buttons) Expanded(child: button)],
  );
}

/// Ключ сообщения после согласия. Списание могло и не пройти: это не ошибка
/// сервера.
String travelAgreedMessage(Booking changed) =>
    switch (changed.travel?.payment?.status) {
      null => 'booking.accepted',
      PaymentStatus.failed when changed.toMe => 'travel.acceptedUnpaid',
      PaymentStatus.failed => 'travel.failedClosed',
      PaymentStatus.charging => 'travel.charging',
      _ => changed.toMe ? 'travel.acceptedToMe' : 'travel.acceptedMine',
    };

/// Спрашивает про отмену и честно говорит, вернутся ли деньги за проезд.
/// [booking] всегда самая свежая: если, пока человек думал, срок возврата
/// прошёл или проезд успели оплатить, спросит ещё раз.
Future<bool> confirmCancel(
  BuildContext context,
  Booking Function() booking,
) async {
  while (true) {
    final t = context.t;
    final text = _cancelText(t, booking());
    final confirmed = await showAppConfirm(
      context,
      title: t('booking.cancelTitle'),
      text: text,
      confirmLabel: t('booking.cancel'),
      cancelLabel: t('common.back'),
    );
    if (!confirmed || !context.mounted) return false;
    if (_cancelText(t, booking()) == text) return true;
  }
}

String _cancelText(Translations t, Booking booking) {
  final payment = booking.travel?.payment;
  return [
    t(
      booking.isWaiting || booking.isMoving
          ? 'booking.cancelAskText'
          : 'booking.cancelText',
    ),
    if (payment != null && payment.status == PaymentStatus.paid)
      t(
        payment.isRefundable(DateTime.now())
            ? 'travel.cancelRefund'
            : 'travel.cancelKeep',
        {'price': t.sum(payment.amount)},
      ),
  ].join('. ');
}

/// Ключ сообщения после отмены.
String cancelledMessage(Booking booking) =>
    switch (booking.travel?.payment?.status) {
      PaymentStatus.refunding ||
      PaymentStatus.refunded => 'travel.cancelledRefund',
      PaymentStatus.released => 'travel.cancelledKeep',
      _ => 'booking.cancelled',
    };

/// Меняет запись и возвращает, что показать: текст по ключу из [success]
/// или причину отказа. При отказе запись уже другая, поэтому ждём свежую:
/// кнопки не должны остаться от прежней.
Future<String> changeBooking(
  Translations t,
  Future<Booking> Function() change, {
  required String Function(Booking changed) success,
}) async {
  try {
    return t(success(await change()));
  } on ApiException catch (error) {
    if (error.code != ApiException.offline) await bookings.load();
    return t.error(error);
  }
}
