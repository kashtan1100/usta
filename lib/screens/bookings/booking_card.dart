import 'package:flutter/material.dart';

import '../../l10n/booking_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_answer.dart';
import '../../widgets/master_avatar.dart';

/// Запись в списке. У новой заявки мастера сразу кнопки ответа.
class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.booking, required this.onTap});

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final note = t.bookingNote(booking);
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
              Text(t.bookingWhen(booking), style: AppText.stat),
              AppStatusLabel(t.bookingStatus(booking), tone: booking.tone),
            ],
          ),
          AppListRow(
            leading: booking.toMe
                ? MasterAvatar.person(
                    id: booking.clientId,
                    name: t.clientName(booking),
                    size: 44,
                  )
                : MasterAvatar.person(
                    id: booking.masterId,
                    name: booking.masterName,
                    size: 44,
                  ),
            title: booking.toMe ? t.clientName(booking) : booking.masterName,
            subtitle: booking.task,
            subtitleMaxLines: 2,
          ),
          if (note != null) Text(note, style: AppText.caption),
          if (booking.toMe && booking.isWaiting) BookingAnswer(booking),
        ],
      ),
    );
  }
}
