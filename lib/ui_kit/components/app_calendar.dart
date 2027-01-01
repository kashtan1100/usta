import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_card.dart';
import 'app_icon.dart';
import 'app_icon_button.dart';

/// Календарь на месяц. Стрелки листают месяцы от [first] до [last].
///
/// Все дни это `DateTime.utc(год, месяц, число)`.
/// Выбранных может быть несколько, это решает [isSelected].
class AppCalendar extends StatefulWidget {
  const AppCalendar({
    super.key,
    required this.first,
    required this.last,
    required this.isEnabled,
    required this.isSelected,
    required this.onTap,
    this.isMarked,
    this.isBusy,
    this.month,
    this.onMonthChanged,
    this.today,
  });

  final DateTime first;
  final DateTime last;

  /// Остальные дни серые и не нажимаются.
  final bool Function(DateTime day) isEnabled;
  final bool Function(DateTime day) isSelected;
  final ValueChanged<DateTime> onTap;

  /// Точка под числом: в этот день что-то есть.
  final bool Function(DateTime day)? isMarked;

  /// Всё время этого дня занято: он красный. Нажимается ли он, решает
  /// [isEnabled]. Под календарём тогда есть пояснение.
  final bool Function(DateTime day)? isBusy;

  /// С какого месяца открыть. Без него это первый, где есть что выбрать.
  final DateTime? month;

  /// Перелистнули на этот месяц, здесь его первое число.
  final ValueChanged<DateTime>? onMonthChanged;

  /// Обводится кружком. Нужно там, где листают и прошлые дни.
  final DateTime? today;

  @override
  State<AppCalendar> createState() => _AppCalendarState();
}

class _AppCalendarState extends State<AppCalendar> {
  late DateTime _month = widget.month ?? _firstUseful();

  /// Месяц, где есть что выбрать: в конце месяца это уже следующий.
  DateTime _firstUseful() {
    var day = widget.first;
    while (!day.isAfter(widget.last)) {
      if (widget.isEnabled(day)) return DateTime.utc(day.year, day.month);
      day = day.add(const Duration(days: 1));
    }
    return DateTime.utc(widget.first.year, widget.first.month);
  }

  DateTime _shifted(int months) =>
      DateTime.utc(_month.year, _month.month + months);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final next = _shifted(1);
    final days = next.difference(_month).inDays;
    // Пустые клетки до первого числа: неделя начинается с понедельника.
    final offset = _month.weekday - 1;
    final canGoBack = _month.isAfter(widget.first);
    final canGoNext = !next.isAfter(widget.last);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        children: [
          Row(
            children: [
              _arrow(AppIcons.back, 'common.prevMonth', canGoBack ? -1 : null),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    t.month(_month),
                    textAlign: TextAlign.center,
                    style: context.text.label,
                  ),
                ),
              ),
              _arrow(AppIcons.next, 'common.nextMonth', canGoNext ? 1 : null),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ExcludeSemantics(
            child: Row(
              children: [
                for (var weekday = 1; weekday <= 7; weekday++)
                  Expanded(
                    child: Text(
                      t.weekdayShort(weekday),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: context.text.small,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          for (var row = 0; row * 7 < offset + days; row++)
            // Недели, которые уже прошли, только занимали бы место.
            if (!DateTime.utc(
              _month.year,
              _month.month,
              row * 7 - offset + 7,
            ).isBefore(widget.first))
              Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: switch (row * 7 + column - offset + 1) {
                        final number when number >= 1 && number <= days => _day(
                          DateTime.utc(_month.year, _month.month, number),
                        ),
                        _ => const SizedBox(height: AppSizes.touch),
                      },
                    ),
                ],
              ),
          if (widget.isBusy != null) _legend(),
        ],
      ),
    );
  }

  /// Что значит красный.
  Widget _legend() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sm,
      AppSpacing.sm,
      AppSpacing.sm,
      AppSpacing.xxs,
    ),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        SizedBox.square(
          dimension: 16,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.colors.busy,
              border: Border.fromBorderSide(
                BorderSide(color: context.colors.onBusy),
              ),
              shape: BoxShape.circle,
            ),
          ),
        ),
        Flexible(
          child: Text(
            context.t('common.busyLegend'),
            style: context.text.caption,
          ),
        ),
      ],
    ),
  );

  /// Листать некуда: вместо стрелки пустое место.
  Widget _arrow(AppIcons icon, String labelKey, int? months) => months == null
      ? const SizedBox.square(dimension: AppSizes.touch)
      : AppIconButton(
          icon: icon,
          label: context.t(labelKey),
          kind: AppIconButtonKind.muted,
          onPressed: () {
            setState(() => _month = _shifted(months));
            widget.onMonthChanged?.call(_month);
          },
        );

  Widget _day(DateTime day) {
    final inRange = !day.isBefore(widget.first) && !day.isAfter(widget.last);
    final enabled = inRange && widget.isEnabled(day);
    final selected = inRange && widget.isSelected(day);
    final marked = inRange && (widget.isMarked?.call(day) ?? false);
    final busy = inRange && (widget.isBusy?.call(day) ?? false);
    final color = selected
        ? context.colors.onInverse
        : busy
        ? context.colors.onBusy
        : enabled
        ? context.colors.ink
        : context.colors.switchOff;

    return Semantics(
      label: [
        context.t.fullDay(day),
        if (busy) context.t('common.busy'),
      ].join(', '),
      button: true,
      enabled: enabled,
      selected: selected,
      onTap: enabled ? () => widget.onTap(day) : null,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey(day),
        onTap: enabled ? () => widget.onTap(day) : null,
        customBorder: const CircleBorder(),
        child: SizedBox(
          height: AppSizes.touch,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (busy && !selected) _circle(context.colors.busy),
              if (day == widget.today && !selected)
                SizedBox.square(
                  dimension: 38,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.fromBorderSide(
                        BorderSide(color: context.colors.primary, width: 1.5),
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              if (selected) _circle(context.colors.inverse),
              Text(
                '${day.day}',
                style: enabled || selected || busy
                    ? context.text.label.copyWith(color: color)
                    : context.text.body.copyWith(color: color),
              ),
              if (marked)
                Positioned(
                  bottom: 3,
                  child: SizedBox.square(
                    dimension: 5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: busy && !selected
                            ? context.colors.onBusy
                            : context.colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _circle(Color color) => SizedBox.square(
    dimension: 38,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}
