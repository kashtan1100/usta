import 'package:flutter/material.dart';

import '../data/bookings.dart';
import '../l10n/booking_labels.dart';
import '../l10n/formats.dart';
import '../l10n/reliability_labels.dart';
import '../l10n/translations.dart';
import '../l10n/travel_labels.dart';
import '../models/booking.dart';
import '../ui_kit/ui_kit.dart';
import 'booking_answer.dart';
import 'master_avatar.dart';
import 'spare_times.dart';

/// Запись в списке. Если она ждёт моего ответа, сразу видны кнопки, у новой
/// заявки мастера ещё сколько ехать, у законченной оценка.
class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.booking, required this.onTap});

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final note = t.bookingNote(booking);
    final silence = t.silenceEffect(booking);
    final review = booking.review;
    final travel = t.travelNote(booking);
    final distance = booking.isWaiting && !booking.isDeal
        ? clientDistance(booking)
        : null;
    final name = booking.toMe ? t.clientName(booking) : booking.masterName;
    return AppCard(
      onTap: onTap,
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
              Text(t.bookingWhen(booking), style: context.text.stat),
              AppStatusLabel(t.bookingStatus(booking), tone: booking.tone),
            ],
          ),
          AppListRow(
            leading: MasterAvatar.person(
              id: booking.toMe ? booking.clientId : booking.masterId,
              name: name,
              size: 44,
            ),
            title: name,
            subtitle: booking.task,
            subtitleMaxLines: 2,
            trailing: review == null ? null : AppStars(review.stars),
          ),
          if (note != null) Text(note, style: context.text.caption),
          if (silence != null) Text(silence, style: context.text.caption),
          if (distance != null)
            Text(
              t('booking.fromMe', {'distance': t.distance(distance)}),
              style: context.text.caption,
            ),
          if (travel != null) Text(travel, style: context.text.captionStrong),
          if (booking.isWaiting && booking.rivals > 0)
            Text(
              t('move.rivals', {'count': booking.rivals}),
              style: context.text.captionStrong,
            ),
          if (booking.isWaiting &&
              booking.toMe &&
              booking.freeSpares.isNotEmpty)
            Text(
              t('spare.count', {'count': booking.freeSpares.length}),
              style: context.text.caption,
            ),
          if (booking.isMoving &&
              booking.can(BookingAction.shift) &&
              !booking.isDeal)
            SpareShift(booking, compact: true)
          else if (booking.isMoving && booking.needsAnswer)
            // Вариантов может быть несколько: они на экране записи.
            AppButton(
              label: t(booking.toMe ? 'move.addTitle' : 'move.choose'),
              onPressed: onTap,
            )
          else if (booking.needsAnswer)
            BookingAnswer(booking),
        ],
      ),
    );
  }
}
