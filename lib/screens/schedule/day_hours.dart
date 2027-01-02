import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';

/// Рабочие часы одного дня недели: ползунок от начала до конца, под ним
/// окна, чтобы закрыть перерыв в середине дня.
class DayHours extends StatefulWidget {
  const DayHours({
    super.key,
    required this.weekday,
    required this.hours,
    required this.onChanged,
  });

  /// С понедельника, с единицы.
  final int weekday;

  /// Часы начала рабочих окон. Пусто: выходной.
  final Set<int> hours;
  final ValueChanged<Set<int>> onChanged;

  @override
  State<DayHours> createState() => _DayHoursState();
}

class _DayHoursState extends State<DayHours> {
  /// Где стоят обе ручки в выходной: там, где их свели.
  int _closedAt = 0;

  /// Положение ручки это граница окна: 0 начало дня, последнее его конец.
  static int _hourAt(int position) => windowHours.first + position * 3;

  /// Номера рабочих окон по порядку.
  List<int> get _open => [
    for (final (index, hour) in windowHours.indexed)
      if (widget.hours.contains(hour)) index,
  ];

  void _drag(int start, int end) {
    if (start == end) _closedAt = start;
    final open = _open;
    // Перерыв, который отметили раньше, остаётся.
    bool isBreak(int index) =>
        open.isNotEmpty &&
        index > open.first &&
        index < open.last &&
        !open.contains(index);
    final picked = {
      for (var index = start; index < end; index++)
        if (!isBreak(index)) windowHours[index],
    };
    widget.onChanged(
      picked.isEmpty && start < end
          ? {...windowHours.getRange(start, end)}
          : picked,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final open = _open;
    final name = t.weekday(widget.weekday);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(child: Text(name, style: context.text.label)),
              Text(
                open.isEmpty
                    ? t('schedule.dayOff')
                    : hoursLabel([for (final index in open) _hourAt(index)]),
                style: open.isEmpty ? context.text.caption : context.text.label,
              ),
            ],
          ),
          AppRangeSlider(
            label: name,
            start: open.firstOrNull ?? _closedAt,
            end: open.isEmpty ? _closedAt : open.last + 1,
            max: windowHours.length,
            text: (position) => '${_hourAt(position)}:00',
            onChanged: _drag,
          ),
          AppChoiceChips(
            values: windowHours,
            labelOf: windowLabel,
            muted: true,
            isSelected: widget.hours.contains,
            onTap: (hour) => widget.onChanged(
              widget.hours.contains(hour)
                  ? ({...widget.hours}..remove(hour))
                  : {...widget.hours, hour},
            ),
          ),
        ],
      ),
    );
  }
}
