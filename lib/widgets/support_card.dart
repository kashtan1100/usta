import 'package:flutter/material.dart';

import '../data/support.dart';
import '../l10n/translations.dart';
import '../models/booking.dart';
import '../models/payment.dart';
import '../models/support.dart';
import '../screens/support/new_ticket_screen.dart';
import '../screens/support/support_screen.dart';
import '../ui_kit/ui_kit.dart';
import 'live_data.dart';

/// Вход в поддержку: список обращений. Ответили: карточка цветная.
class SupportCard extends StatelessWidget {
  const SupportCard({super.key, this.isLive = true});

  /// false: непрочитанное уже обновляет сам экран.
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final card = ListenableBuilder(
      listenable: support,
      builder: (context, _) {
        final t = context.t;
        final unread = support.unreadCount;
        return AppLinkCard(
          icon: AppIcons.support,
          title: t('support.title'),
          hint: unread > 0
              ? t('support.unread', {'count': unread})
              : t('support.hint'),
          selected: unread > 0,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            openScreen(context, const SupportScreen());
          },
        );
      },
    );
    return isLive
        ? LiveData(
            every: const Duration(seconds: 10),
            load: support.load,
            child: card,
          )
        : card;
  }
}

/// «Написать в поддержку» о том, что на экране: тема и запись уже выбраны.
class AskSupportCard extends StatelessWidget {
  const AskSupportCard({
    super.key,
    required this.topic,
    required this.toMe,
    this.booking,
  });

  /// О записи. Тему подсказывает то, что с ней случилось.
  AskSupportCard.booking(Booking this.booking, {super.key})
    : topic = _topicOf(booking),
      toMe = booking.toMe;

  final SupportTopic topic;

  /// Пишет мастер.
  final bool toMe;
  final Booking? booking;

  static SupportTopic _topicOf(Booking booking) {
    final bill = booking.bill;
    final payments = [bill?.payment, booking.travel?.payment];
    if (booking.status == BookingStatus.noShow) return SupportTopic.noShow;
    if (bill?.problem != null) return SupportTopic.work;
    return payments.any((one) => one?.status == PaymentStatus.failed)
        ? SupportTopic.payment
        : SupportTopic.booking;
  }

  @override
  Widget build(BuildContext context) => AppLinkCard(
    icon: AppIcons.support,
    title: context.t('support.write'),
    hint: context.t(
      booking == null ? 'support.writeHint' : 'support.aboutBooking',
    ),
    onTap: () {
      FocusManager.instance.primaryFocus?.unfocus();
      openScreen(
        context,
        NewTicketScreen(topic: topic, toMe: toMe, booking: booking),
      );
    },
  );
}
