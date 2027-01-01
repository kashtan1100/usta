import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/chat.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_answer.dart';
import '../../widgets/booking_card.dart';
import '../../widgets/live_bookings.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/spare_times.dart';
import '../booking/booking_screen.dart';
import 'move_offer.dart';

/// Все клиенты, которым мастеру нужно предложить другое время, в одном
/// месте. Ниже те, кто уже выбирает. Макета нет.
class MovesScreen extends StatelessWidget {
  const MovesScreen({super.key});

  @override
  Widget build(BuildContext context) => LiveBookings(
    child: ListenableBuilder(
      listenable: bookings,
      builder: (context, _) {
        final t = context.t;
        final moving = [
          for (final booking in bookings.list ?? const <Booking>[])
            if (booking.toMe && booking.isMoving) booking,
        ]..sort((a, b) => a.respondBy.compareTo(b.respondBy));
        final mine = moving.where((booking) => booking.needsAnswer).toList();
        final waiting = moving.where((booking) => !booking.needsAnswer);
        void open(Booking booking) => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => BookingScreen(booking)));
        return AppPage(
          title: t('move.title'),
          maxWidth: AppLayout.of(context).isDesktop
              ? AppWidth.page
              : AppWidth.form,
          children: [
            if (moving.isEmpty)
              AppEmpty(
                icon: AppIcons.calendar,
                title: t('move.empty'),
                hint: t('move.emptyHint'),
              ),
            if (mine.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.lg,
                children: [
                  Text(t('move.hint'), style: context.text.body),
                  _grid([
                    for (final booking in mine)
                      _ClientCard(
                        booking,
                        key: ValueKey(booking.id),
                        onOpen: () => open(booking),
                      ),
                  ]),
                ],
              ),
            if (waiting.isNotEmpty)
              AppSection(
                title: t('move.waiting'),
                count: waiting.length,
                child: _grid([
                  for (final booking in waiting)
                    BookingCard(
                      key: ValueKey(booking.id),
                      booking: booking,
                      onTap: () => open(booking),
                    ),
                ]),
              ),
          ],
        );
      },
    ),
  );

  Widget _grid(List<Widget> children) => AppGrid(
    minItemWidth: 330,
    gap: AppSpacing.lg,
    rowGap: AppSpacing.lg,
    children: children,
  );
}

/// Клиент, время, которое он хотел, и что ему предложить.
class _ClientCard extends StatelessWidget {
  const _ClientCard(this.booking, {super.key, required this.onOpen});

  final Booking booking;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final name = t.clientName(booking);
    final note = t.bookingNote(booking);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: AppListRow(
              leading: MasterAvatar.peer(
                ChatPeer.booking(booking),
                name: name,
                size: 44,
              ),
              title: name,
              subtitle:
                  '${t('move.wanted', {'time': t.bookingWhen(booking, inside: true)})}'
                  '\n${booking.task}',
              subtitleMaxLines: 4,
              trailing: AppIcon(
                AppIcons.next,
                size: 20,
                color: context.colors.textSecondary,
              ),
            ),
          ),
          if (note != null) Text(note, style: context.text.caption),
          if (booking.can(BookingAction.shift)) SpareShift(booking),
          MoveOffer(booking),
          BookingAnswer(booking),
        ],
      ),
    );
  }
}
