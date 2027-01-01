import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../data/schedule.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';

/// «Моё расписание»: рабочие окна по дням недели и отдельные выходные.
/// Открывается из кабинета мастера. Макета нет.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  /// С правками. null, пока не загрузили.
  MasterSchedule? _schedule;
  ApiException? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final schedule = await loadSchedule();
      if (mounted) setState(() => _schedule = schedule);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _save(MasterSchedule schedule) async {
    final waiting = schedule.waitingClosed;
    if (waiting > 0) {
      final t = context.t;
      final confirmed = await showAppConfirm(
        context,
        title: t('schedule.closeTitle'),
        text: t('schedule.closeText', {'count': waiting}),
        confirmLabel: t('common.save'),
        cancelLabel: t('common.back'),
        isDanger: false,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _saving = true);
    String message;
    try {
      final saved = await saveSchedule(schedule);
      if (!mounted) return;
      _schedule = saved;
      message = saved.moved == 0
          ? context.t('profile.saved')
          : context.t('schedule.savedMoved', {'count': saved.moved});
      if (saved.moved > 0) unawaited(bookings.load());
    } on ApiException catch (error) {
      if (!mounted) return;
      message = context.t.error(error);
    }
    setState(() => _saving = false);
    showAppMessage(context, message);
  }

  /// Пока сохраняем, правки не принимаем: ответ сервера их бы затёр.
  void _set(MasterSchedule schedule) {
    if (!_saving) setState(() => _schedule = schedule);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final schedule = _schedule;
    final error = _error;
    if (schedule == null) {
      return AppPage(
        title: t('schedule.title'),
        children: [
          if (error == null)
            AppLoading(label: t('common.loading'))
          else
            AppEmpty(
              icon: AppIcons.offline,
              title: t.error(error),
              hint: t('error.retryHint'),
              action: AppButton(label: t('common.retry'), onPressed: _load),
            ),
        ],
      );
    }

    final hours = _hours(schedule);
    final daysOff = _daysOff(schedule);
    return AppPage(
      title: t('schedule.title'),
      maxWidth: AppLayout.of(context).isDesktop ? AppWidth.page : AppWidth.form,
      bottom: AppButton(
        label: t('common.save'),
        loading: _saving,
        onPressed: () => _save(schedule),
      ),
      children: AppLayout.of(context).isDesktop
          ? [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.section,
                children: [
                  Expanded(flex: 3, child: hours),
                  Expanded(flex: 2, child: daysOff),
                ],
              ),
            ]
          : [hours, daysOff],
    );
  }

  Widget _hours(MasterSchedule schedule) {
    final t = context.t;
    return AppSection(
      title: t('schedule.hours'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Text(t('schedule.hoursHint'), style: context.text.caption),
          AppGrid(
            minItemWidth: 310,
            children: [
              for (final (index, day) in schedule.hours.indexed)
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.sm,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.weekday(index + 1),
                              style: context.text.label,
                            ),
                          ),
                          if (day.isEmpty)
                            Text(
                              t('schedule.dayOff'),
                              style: context.text.caption,
                            ),
                        ],
                      ),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final hour in windowHours)
                            AppChip(
                              label: windowLabel(hour),
                              muted: true,
                              selected: day.contains(hour),
                              onTap: () =>
                                  _set(schedule.toggleHour(index + 1, hour)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _daysOff(MasterSchedule schedule) {
    final t = context.t;
    return AppSection(
      title: t('schedule.daysOff'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Text(t('schedule.daysOffHint'), style: context.text.caption),
          AppCalendar(
            first: schedule.from,
            last: schedule.to,
            // День недели и так нерабочий: закрывать нечего.
            isEnabled: (day) =>
                schedule.daysOff.contains(day) ||
                (schedule.isWorking(day) && !schedule.busyDays.contains(day)),
            isSelected: schedule.daysOff.contains,
            isMarked: schedule.busyDays.contains,
            isBusy: schedule.fullDays.contains,
            onTap: (day) => _set(schedule.toggleDayOff(day)),
          ),
        ],
      ),
    );
  }
}
