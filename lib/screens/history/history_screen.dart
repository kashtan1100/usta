import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/paged.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_card.dart';
import '../../widgets/paged_view.dart';
import '../booking/booking_screen.dart';

/// Все закрытые записи, сначала новые. Макета нет.
/// У мастера: кто нанимал, когда, что делал и какую оценку поставил.
/// У клиента: кто к нему приходил.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.toMe});

  final bool toMe;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _onlyDone = false;

  late final _history = PagedList<Booking>(
    (before) =>
        bookings.loadHistory(before, toMe: widget.toMe, onlyDone: _onlyDone),
  );

  @override
  void dispose() {
    _history.dispose();
    super.dispose();
  }

  void _filter(bool onlyDone) {
    if (onlyDone == _onlyDone) return;
    setState(() => _onlyDone = onlyDone);
    _history.restart();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('history.title'),
      gap: AppSpacing.lg,
      maxWidth: AppWidth.page,
      children: [
        Text(
          t(widget.toMe ? 'history.toMeHint' : 'history.mineHint'),
          style: context.text.lead,
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final done in [false, true])
              AppChip(
                label: t(done ? 'history.done' : 'common.all'),
                selected: done == _onlyDone,
                onTap: () => _filter(done),
              ),
          ],
        ),
        // Отзыв могли оставить прямо отсюда.
        ListenableBuilder(
          listenable: bookings,
          builder: (context, _) => PagedView(
            list: _history,
            itemBuilder: (item) {
              final booking = bookings.byId(item.id) ?? item;
              return BookingCard(
                key: ValueKey(booking.id),
                booking: booking,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BookingScreen(booking),
                  ),
                ),
              );
            },
            empty: AppEmpty(
              icon: AppIcons.calendar,
              title: t('history.empty'),
              hint: t('history.emptyHint'),
            ),
          ),
        ),
      ],
    );
  }
}
