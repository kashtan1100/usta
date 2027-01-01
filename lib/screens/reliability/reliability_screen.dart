import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../data/money.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/reliability_labels.dart';
import '../../l10n/translations.dart';
import '../../models/reliability.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/live_data.dart';
import '../booking/booking_screen.dart';
import '../schedule/schedule_screen.dart';
import '../zone/zone_screen.dart';

/// Надёжность вошедшего мастера: какой уровень, сколько осталось до
/// ограничения, как вернуться и какие записи повлияли. Макета нет.
/// Все числа и сроки с сервера.
class ReliabilityScreen extends StatefulWidget {
  const ReliabilityScreen({super.key});

  @override
  State<ReliabilityScreen> createState() => _ReliabilityScreenState();
}

class _ReliabilityScreenState extends State<ReliabilityScreen> {
  bool _opening = false;

  void _push(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _open(ReliabilityEvent event) async {
    if (_opening) return;
    _opening = true;
    try {
      final booking = await bookings.find(event.bookingId);
      if (mounted) _push(BookingScreen(booking));
    } on ApiException catch (error) {
      if (mounted) showAppMessage(context, context.t.error(error));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 30),
    load: reliability.load,
    child: ListenableBuilder(
      listenable: reliability,
      builder: (context, _) {
        final t = context.t;
        final value = reliability.value;
        final error = reliability.error;
        final isDesktop = AppLayout.of(context).isDesktop;
        return AppPage(
          title: t('reliability.title'),
          maxWidth: isDesktop ? AppWidth.page : AppWidth.form,
          children: [
            if (value == null)
              error == null
                  ? AppLoading(label: t('common.loading'))
                  : AppEmpty(
                      icon: AppIcons.offline,
                      title: t.error(error),
                      hint: t('error.retryHint'),
                      action: AppButton(
                        label: t('common.retry'),
                        onPressed: reliability.load,
                      ),
                    )
            else if (isDesktop)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.section,
                children: [
                  Expanded(child: _column([_now(value), _ways(value)])),
                  Expanded(child: _column([_events(value), _levels(value)])),
                ],
              )
            else ...[
              _now(value),
              _ways(value),
              _events(value),
              _levels(value),
            ],
          ],
        );
      },
    ),
  );

  Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.section,
    children: children,
  );

  /// Уровень, что он значит, и числа, из которых он вышел.
  Widget _now(Reliability value) {
    final t = context.t;
    final accepts = value.acceptsOf10;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          AppStatusLabel(
            t.reliabilityLevel(value.level),
            tone: value.level.tone,
          ),
          Text(t.reliabilitySummary(value), style: context.text.section),
          Text(
            t(switch (value.level) {
              ReliabilityLevel.ok => 'reliability.okText',
              ReliabilityLevel.warning => 'reliability.warningText',
              ReliabilityLevel.lowered => 'reliability.loweredText',
              ReliabilityLevel.paused => 'reliability.pausedText',
            }),
            style: context.text.body,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              for (final (number, label) in [
                (t.points(value.points), 'reliability.points'),
                ('${value.total}', 'reliability.total'),
                ('${value.percent}%', 'reliability.percent'),
              ])
                Expanded(
                  child: AppStat(value: number, label: t(label)),
                ),
            ],
          ),
          Text(
            [
              t('reliability.period', {
                'days': t('common.days', {'count': value.days}),
              }),
              if (value.level == ReliabilityLevel.paused)
                t('reliability.clientsPaused', {'text': t('master.paused')})
              else if (accepts == null)
                t('reliability.clientsNothing')
              else
                t('reliability.clientsSee', {'count': accepts}),
            ].map((text) => '$text.').join(' '),
            style: context.text.caption,
          ),
        ],
      ),
    );
  }

  /// Как вернуться и как не доводить до отказа.
  Widget _ways(Reliability value) {
    final t = context.t;
    final isPaused = value.level == ReliabilityLevel.paused;
    final counted = value.events.where((event) => event.counted);
    // События идут от новых к старым.
    final oldest = counted.lastOrNull;
    return AppSection(
      title: t(
        value.level == ReliabilityLevel.ok || isPaused
            ? 'reliability.avoid'
            : 'reliability.back',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          if (!isPaused)
            Text(t('reliability.backAccept'), style: context.text.body),
          if (!isPaused && oldest != null)
            Text(
              t('reliability.backTime', {
                'days': t('common.days', {'count': value.days}),
                'date': t.dayAhead(
                  dayOf(oldest.at.add(Duration(days: value.days))),
                  today: dayOf(DateTime.now()),
                ),
              }),
              style: context.text.body,
            ),
          _link(
            AppIcons.calendar,
            'schedule.title',
            'reliability.useSchedule',
            const ScheduleScreen(),
          ),
          _link(
            AppIcons.route,
            'zone.title',
            'reliability.useZone',
            const ZoneScreen(),
          ),
        ],
      ),
    );
  }

  Widget _link(AppIcons icon, String title, String hint, Widget screen) =>
      AppCard(
        onTap: () => _push(screen),
        child: AppListRow(
          leading: AppIcon(icon, color: context.colors.textSecondary),
          title: context.t(title),
          subtitle: context.t(hint),
          trailing: AppIcon(
            AppIcons.next,
            size: 20,
            color: context.colors.textSecondary,
          ),
        ),
      );

  Widget _events(Reliability value) {
    final t = context.t;
    return AppSection(
      title: t('reliability.events'),
      child: value.events.isEmpty
          ? AppEmpty(
              icon: AppIcons.check,
              title: t('reliability.empty'),
              hint: t('reliability.emptyHint'),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [for (final event in value.events) _event(event)],
            ),
    );
  }

  Widget _event(ReliabilityEvent event) {
    final t = context.t;
    final name = event.clientName.isEmpty
        ? t('booking.client')
        : event.clientName;
    return AppCard(
      onTap: () => _open(event),
      child: AppListRow(
        title: t(switch (event.kind) {
          ReliabilityKind.declined => 'reliability.declined',
          ReliabilityKind.declinedFar => 'reliability.declinedFar',
          ReliabilityKind.silent => 'reliability.silent',
          ReliabilityKind.noShow => 'reliability.noShow',
        }),
        subtitle: [
          '$name, ${t.date(toTashkent(event.at), now: toTashkent(DateTime.now()))}',
          event.task,
          if (!event.counted)
            t(
              event.sameClient
                  ? 'reliability.sameClient'
                  : 'reliability.beforePause',
            ),
        ].join('\n'),
        subtitleMaxLines: 5,
        trailing: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 110),
          child: Text(
            event.counted ? '+${t.points(event.points)}' : t('reliability.off'),
            textAlign: TextAlign.end,
            style: context.text.captionStrong.copyWith(
              color: event.counted
                  ? context.colors.ink
                  : context.colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  /// С чего начинается каждый уровень. Нынешний выделен.
  Widget _levels(Reliability value) {
    final t = context.t;
    return AppSection(
      title: t('reliability.levels'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          for (final limit in value.levels)
            AppCard(
              selected: limit.level == value.level,
              child: AppListRow(
                title: limit.level == ReliabilityLevel.paused
                    // Срок всегда следующей паузы, не той, что идёт.
                    ? t(
                        limit.level == value.level
                            ? 'reliability.pauseNext'
                            : 'reliability.pauseFor',
                        {
                          'days': t('common.days', {
                            'count': value.nextPauseDays,
                          }),
                        },
                      )
                    : t.reliabilityLevel(limit.level),
                subtitle: t('reliability.limit', {
                  'points': t.points(limit.points),
                  'percent': limit.percent,
                }),
              ),
            ),
          Text(t('reliability.pauseGrows'), style: context.text.body),
          Text(t('reliability.rules'), style: context.text.caption),
        ],
      ),
    );
  }
}
