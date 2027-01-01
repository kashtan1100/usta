import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../data/paged.dart';
import '../../data/reviews.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/rating.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/rating_summary.dart';
import '../booking/booking_screen.dart';

/// Рейтинг вошедшего мастера: из чего сложился и что его изменило.
/// Макета нет. Нажатие на событие открывает запись, из-за которой оно было.
class RatingScreen extends StatefulWidget {
  const RatingScreen({super.key});

  @override
  State<RatingScreen> createState() => _RatingScreenState();
}

class _RatingScreenState extends State<RatingScreen> {
  final _events = PagedList<RatingEvent>(loadRatingEvents);
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    session.refresh();
  }

  @override
  void dispose() {
    _events.dispose();
    super.dispose();
  }

  Future<void> _open(RatingEvent event) async {
    if (_opening) return;
    _opening = true;
    try {
      final booking = await bookings.find(event.bookingId);
      if (!mounted) return;
      await openScreen(context, BookingScreen(booking));
      // Там могли оспорить неявку.
      if (mounted) await _events.restart();
    } on ApiException catch (error) {
      if (mounted) showAppMessage(context, context.t.error(error));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('rating.mine'),
      children: [
        ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            final master = session.ownMaster;
            // Вышли из аккаунта, пока экран ещё закрывается.
            return master == null
                ? const SizedBox.shrink()
                : RatingSummary(master);
          },
        ),
        AppSection(
          title: t('rating.events'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [
              Text(t('rating.deltaHint'), style: context.text.caption),
              PagedView(
                list: _events,
                itemBuilder: _event,
                minItemWidth: AppWidth.form,
                empty: AppEmpty(
                  icon: AppIcons.star,
                  title: t('rating.eventsEmpty'),
                  hint: t('rating.eventsEmptyHint'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _event(RatingEvent event) {
    final t = context.t;
    final key = 'rating.${event.kind}';
    final stars = event.stars;
    return AppCard(
      onTap: () => _open(event),
      child: AppListRow(
        title: [
          t.has(key) ? t(key) : event.about,
          if (event.kind == 'review' && stars != null) '${stars.round()}',
        ].join(', '),
        subtitle: [
          event.clientName.isEmpty ? t('booking.client') : event.clientName,
          t.date(toTashkent(event.at), now: toTashkent(DateTime.now())),
        ].join(', '),
        trailing: _effect(event),
      ),
    );
  }

  Widget _effect(RatingEvent event) {
    final t = context.t;
    final delta = event.delta;
    final (text, color) = switch (delta) {
      _ when event.voided => (t('rating.voided'), context.colors.textSecondary),
      _ when event.disputed && event.masterWon == null => (
        t('rating.disputed'),
        context.colors.textSecondary,
      ),
      _ when event.masterWon == true => (
        t('rating.dismissed'),
        context.colors.textSecondary,
      ),
      _ when !event.counted => (t('rating.off'), context.colors.textSecondary),
      // Единственное событие: сравнивать не с чем.
      null => (
        event.stars == null ? '' : t.rating(event.stars!),
        context.colors.onPrimarySoft,
      ),
      _ when delta.abs() < 0.005 => (
        t('rating.tiny'),
        context.colors.textSecondary,
      ),
      _ => (
        t.ratingDelta(delta),
        delta > 0 ? context.colors.onPrimarySoft : context.colors.danger,
      ),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 110),
      child: Text(
        text,
        textAlign: TextAlign.end,
        style: context.text.captionStrong.copyWith(color: color),
      ),
    );
  }
}
