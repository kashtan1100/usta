import 'package:flutter/material.dart';

import '../l10n/booking_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/schedule.dart';
import '../ui_kit/ui_kit.dart';

/// Выбор сразу многих окон: дни подряд двумя нажатиями или окна по одному.
/// Под календарём всё выбранное коротким списком, [WindowList].
///
/// Отрезков дней может быть несколько, каждый новый добавляется к прежним.
class WindowsPicker extends StatefulWidget {
  const WindowsPicker({
    super.key,
    required this.slots,
    required this.picked,
    required this.onChanged,
    required this.listLabel,
    this.max,
    this.except,
    this.day,
  });

  final FreeSlots slots;

  /// Выбранные окна по порядку, только свободные.
  final List<(DateTime, int)> picked;
  final ValueChanged<List<(DateTime, int)>> onChanged;

  /// Подпись над списком выбранного.
  final String listLabel;

  /// Больше стольких окон не отметить. null: сколько угодно.
  final int? max;

  /// Это окно выбрать нельзя.
  final (DateTime, int)? except;

  /// Какой день открыть, когда отмечают окна по одному.
  final DateTime? day;

  @override
  State<WindowsPicker> createState() => _WindowsPickerState();
}

class _WindowsPickerState extends State<WindowsPicker> {
  /// Дни подряд, иначе окна по одному.
  bool _isRange = true;

  /// Отрезок, который выбирают сейчас. [_to] null: пока один день.
  DateTime? _from;
  DateTime? _to;

  /// Что было выбрано до этого отрезка.
  var _before = <(DateTime, int)>[];

  /// Окна, которые берём в каждый из дней отрезка.
  final _hours = {...windowHours};
  late DateTime? _day = widget.day ?? widget.picked.firstOrNull?.$1;

  FreeSlots get _slots => widget.slots;

  void _setMode(int index) => setState(() {
    _isRange = index == 0;
    _from = _to = null;
  });

  /// Первое нажатие ставит один день, второе тянет до другого, третье
  /// начинает новый отрезок.
  void _tapRange(DateTime day) {
    final from = _from;
    setState(() {
      if (from == null || _to != null) {
        _before = widget.picked;
        _from = day;
        _to = null;
      } else if (day.isBefore(from)) {
        _from = day;
        _to = from;
      } else {
        _to = day;
      }
    });
    _fillRange();
  }

  void _tapHour(int hour) {
    setState(() {
      if (!_hours.remove(hour)) _hours.add(hour);
    });
    _fillRange();
  }

  bool _inRange(DateTime day) =>
      _from != null && !day.isBefore(_from!) && !day.isAfter(_to ?? _from!);

  /// Берёт все свободные окна этих дней. Занятые и выходные пропускает.
  void _fillRange() {
    final added = sortedWindows([
      for (final MapEntry(key: day, value: hours) in _slots.days.entries)
        if (_inRange(day))
          for (final hour in hours)
            if (_hours.contains(hour) &&
                (day, hour) != widget.except &&
                !_before.contains((day, hour)))
              (day, hour),
    ]);
    final max = widget.max;
    // Не влезло: остаются ближайшие дни отрезка.
    final room = max == null ? added.length : max - _before.length;
    widget.onChanged(
      sortedWindows([..._before, ...added.take(room < 0 ? 0 : room)]),
    );
  }

  void _toggle((DateTime, int) window) => widget.onChanged(
    widget.picked.contains(window)
        ? [
            for (final other in widget.picked)
              if (other != window) other,
          ]
        : sortedWindows([...widget.picked, window]),
  );

  void _remove(List<(DateTime, int)> windows) {
    // Отрезок уже не тот: следующее нажатие начнёт новый.
    setState(() => _from = _to = null);
    widget.onChanged([
      for (final window in widget.picked)
        if (!windows.contains(window)) window,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final picked = widget.picked;
    final days = {for (final (day, _) in picked) day};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.section,
      children: [
        AppSegmented(
          labels: [t('windows.daysInRow'), t('windows.oneByOne')],
          selected: _isRange ? 0 : 1,
          onChanged: _setMode,
        ),
        AppCalendar(
          first: _slots.from,
          last: _slots.to,
          isEnabled: _slots.days.containsKey,
          isBusy: _slots.isFull,
          isSelected: (day) =>
              _isRange ? days.contains(day) || day == _from : day == _day,
          isMarked: (day) => !_isRange && days.contains(day),
          onTap: (day) =>
              _isRange ? _tapRange(day) : setState(() => _day = day),
        ),
        if (_isRange)
          _range(context)
        else if (_day case final day?)
          _windows(context, day),
        if (picked.isNotEmpty)
          AppField(
            label: widget.listLabel,
            child: WindowList(windows: picked, onRemove: _remove),
          ),
      ],
    );
  }

  /// Что нажать дальше и часы на все дни отрезка сразу.
  Widget _range(BuildContext context) {
    final t = context.t;
    final hasBusy = _slots.busy.entries.any(
      (day) => _inRange(day.key) && day.value.any(_hours.contains),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Text(
          t(
            _from == null
                ? 'windows.rangeHint'
                : _to == null
                ? 'windows.rangeNext'
                : 'windows.rangeAgain',
          ),
          style: context.text.caption,
        ),
        if (_from != null)
          AppField(
            label: t('windows.rangeHours'),
            child: AppChoiceChips(
              values: windowHours,
              labelOf: windowLabel,
              isSelected: _hours.contains,
              onTap: _tapHour,
            ),
          ),
        if (hasBusy) Text(t('windows.rangeBusy'), style: context.text.caption),
      ],
    );
  }

  /// Окна одного дня.
  Widget _windows(BuildContext context, DateTime day) {
    final isFull = widget.max != null && widget.picked.length >= widget.max!;
    return AppField(
      label: context.t.fullDay(day),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final hour in windowHours)
            if (widget.picked.contains((day, hour)) case final selected)
              AppChip(
                label: windowLabel(hour),
                icon: selected ? AppIcons.check : null,
                selected: selected,
                busy: _slots.isBusy(day, hour),
                onTap:
                    _slots.isFree(day, hour) &&
                        (day, hour) != widget.except &&
                        (selected || !isFull)
                    ? () => _toggle((day, hour))
                    : null,
              ),
        ],
      ),
    );
  }
}

/// Много окон коротко: «3 января – 7 января, 9–21». Дни подряд с одинаковыми
/// часами стоят одной строкой.
class WindowList extends StatelessWidget {
  const WindowList({super.key, required this.windows, this.onRemove});

  /// День и час начала окна, по порядку.
  final List<(DateTime, int)> windows;

  /// Убрать всю строку. null: только показать.
  final ValueChanged<List<(DateTime, int)>>? onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final onRemove = this.onRemove;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xxs,
      children: [
        for (final group in windowGroups(windows))
          if (t.windowGroup(group) case final label)
            onRemove == null
                ? Text(label, style: context.text.label)
                : Row(
                    spacing: AppSpacing.sm,
                    children: [
                      Expanded(child: Text(label, style: context.text.label)),
                      AppIconButton(
                        icon: AppIcons.close,
                        label: t('move.remove', {'time': label}),
                        kind: AppIconButtonKind.muted,
                        onPressed: () => onRemove(group),
                      ),
                    ],
                  ),
      ],
    );
  }
}
