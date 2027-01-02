import 'package:flutter/material.dart';

import '../l10n/booking_labels.dart';
import '../l10n/reliability_labels.dart';
import '../l10n/translations.dart';
import '../l10n/travel_labels.dart';
import '../l10n/trip_labels.dart';
import '../models/booking.dart';
import '../models/chat.dart';
import '../ui_kit/ui_kit.dart';
import 'booking_answer.dart';
import 'master_avatar.dart';
import 'spare_times.dart';

/// Запись в списке. Если она ждёт моего ответа, сразу видны кнопки, у новой
/// заявки мастера ещё далеко ли ехать и его ли это зона, у законченной оценка.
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
    final trip = t.tripNote(booking);
    final name = booking.toMe ? t.clientName(booking) : booking.masterName;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          AppCardTitle(
            t.bookingWhen(booking),
            label: t.bookingStatus(booking),
            tone: booking.tone,
            style: context.text.stat,
          ),
          AppListRow(
            leading: MasterAvatar.peer(
              ChatPeer.booking(booking),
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
          if (trip != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                AppIcon(
                  AppIcons.pin,
                  size: 20,
                  color: context.colors.textSecondary,
                ),
                Expanded(child: Text(trip, style: context.text.caption)),
              ],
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
