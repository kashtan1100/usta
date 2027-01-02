import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/schedule.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/slots_view.dart';
import '../../widgets/windows_picker.dart';

/// Что мастер отметил. [days] пусто: пусть подбирает сервер. [minutes]:
/// сколько займёт работа, он мог увеличить это здесь же.
typedef WorkTimes = ({Map<DateTime, List<int>> days, int minutes});

/// Мастер сам отмечает время для работы по смете: дни подряд или отдельные
/// окна. Макета нет. Закрывается с [WorkTimes].
class EstimateTimesScreen extends StatefulWidget {
  const EstimateTimesScreen(
    this.booking, {
    super.key,
    required this.initial,
    required this.minutes,
    required this.maxMinutes,
  });

  final Booking booking;
  final Map<DateTime, List<int>> initial;

  /// Сколько работа займёт по смете и сколько можно поставить самое большее.
  final int minutes;
  final int maxMinutes;

  @override
  State<EstimateTimesScreen> createState() => _EstimateTimesScreenState();
}

class _EstimateTimesScreenState extends State<EstimateTimesScreen> {
  static const _windowMinutes = 3 * 60;

  late final _loader = SlotsLoader(() => loadBookingSlots(widget.booking.id));
  late List<(DateTime, int)> _picked = [
    for (final MapEntry(key: day, value: hours) in widget.initial.entries)
      for (final hour in hours) (day, hour),
  ];
  late int _minutes = widget.minutes;

  @override
  void dispose() {
    _loader.dispose();
    super.dispose();
  }

  /// Без тех, что успели занять.
  List<(DateTime, int)> _free(FreeSlots slots) => sortedWindows(
    _picked.where((window) => slots.isFree(window.$1, window.$2)),
  );

  void _done(FreeSlots slots) {
    final days = <DateTime, List<int>>{};
    for (final (day, hour) in _free(slots)) {
      (days[day] ??= []).add(hour);
    }
    Navigator.of(context).pop<WorkTimes>((days: days, minutes: _minutes));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _loader,
    builder: (context, _) {
      final t = context.t;
      final slots = _loader.slots;
      final isEmpty = SlotsPlaceholder.isNeeded(_loader);
      final picked = slots == null ? const <(DateTime, int)>[] : _free(slots);
      return AppPage(
        title: t('estimate.timesTitle'),
        gap: 24,
        bottom: slots == null || isEmpty
            ? null
            : AppButton(
                label: t(picked.isEmpty ? 'estimate.autoTimes' : 'move.add'),
                onPressed: () => _done(slots),
              ),
        children: [
          Text(t('estimate.timesHint'), style: context.text.body),
          if (slots == null || isEmpty)
            SlotsPlaceholder(_loader)
          else ...[
            WindowsPicker(
              slots: slots,
              picked: picked,
              listLabel: t('estimate.timesPicked'),
              onChanged: (windows) => setState(() => _picked = windows),
            ),
            _total(picked.length * _windowMinutes, picked.length),
          ],
        ],
      );
    },
  );

  /// Сколько отметили и хватит ли на это работы: сервер займёт только
  /// столько, сколько часов в смете.
  Widget _total(int marked, int count) {
    final t = context.t;
    final minutes = min(marked, widget.maxMinutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Text(
          t('estimate.timesCount', {'count': count}),
          style: context.text.captionStrong,
        ),
        // Хотя бы одно окно останется пустым.
        if (minutes - _windowMinutes >= _minutes) ...[
          AppNotice(
            title: t('estimate.timesMore', {
              'marked': t.workMinutes(marked),
              'time': t.workMinutes(_minutes),
            }),
            text: t('estimate.timesMoreHint'),
          ),
          AppButton(
            label: t('estimate.setMinutes', {'time': t.workMinutes(minutes)}),
            kind: AppButtonKind.secondary,
            onPressed: () => setState(() => _minutes = minutes),
          ),
        ] else
          Text(
            t('estimate.timesNeed', {'time': t.workMinutes(_minutes)}),
            style: context.text.caption,
          ),
      ],
    );
  }
}
