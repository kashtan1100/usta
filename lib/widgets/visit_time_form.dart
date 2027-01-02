import 'package:flutter/material.dart';

import '../data/schedule.dart';
import '../l10n/translations.dart';
import '../models/booking.dart';
import '../models/schedule.dart';
import '../ui_kit/ui_kit.dart';
import 'slots_view.dart';
import 'time_option.dart';

/// Мастер уточняет время: сколько окон подряд займёт работа и примерно
/// во сколько он приедет. Приехать обещает в первое окно.
class VisitTimeForm extends StatelessWidget {
  const VisitTimeForm({
    super.key,
    required this.value,
    required this.free,
    required this.onChanged,
  });

  final VisitTime value;

  /// Свободные окна подряд, начиная с первого: больше не занять.
  final List<int> free;
  final ValueChanged<VisitTime> onChanged;

  void _set({List<int>? hours, String? arriveAt}) => onChanged(
    VisitTime(day: value.day, hours: hours ?? value.hours, arriveAt: arriveAt),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final first = value.hours.first;
    final now = DateTime.now();
    final arrivals = [
      for (var half = 0; half < 6; half++)
        if (windowStart(
          value.day,
          first,
        ).add(Duration(minutes: 30 * half)).isAfter(now))
          '${'${first + half ~/ 2}'.padLeft(2, '0')}:'
              '${half.isEven ? '00' : '30'}',
    ];
    Widget chips(List<Widget> children) => Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: children,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xl,
      children: [
        // Занять можно только одно окно: выбирать не из чего.
        if (free.length > 1)
          AppField(
            label: t('visit.length'),
            child: chips([
              for (var count = 1; count <= free.length; count++)
                AppChip(
                  label: '$first–${first + count * 3}',
                  selected: value.hours.length == count,
                  onTap: () => _set(
                    hours: free.sublist(0, count),
                    arriveAt: value.arriveAt,
                  ),
                ),
            ]),
          ),
        if (arrivals.isNotEmpty)
          AppField(
            label: t('visit.arrive'),
            child: chips([
              for (final time in arrivals)
                AppChip(
                  label: time,
                  selected: time == value.arriveAt,
                  // Второе нажатие снимает: час называть не обязательно.
                  onTap: () =>
                      _set(arriveAt: time == value.arriveAt ? null : time),
                ),
            ]),
          ),
      ],
    );
  }
}

/// То же для заявки, на которую мастер отвечает: день и первое окно выбрал
/// клиент. Отметил несколько: мастер берёт любое. Сама узнаёт, сколько окон
/// подряд свободно.
class BookingTimeForm extends StatefulWidget {
  const BookingTimeForm({
    super.key,
    required this.booking,
    required this.value,
    required this.onChanged,
    this.onlySpare = false,
  });

  final Booking booking;

  /// Только запасные: главное время занято или его меняют.
  final bool onlySpare;
  final VisitTime value;
  final ValueChanged<VisitTime> onChanged;

  /// Как просил клиент.
  static VisitTime initial(Booking booking) =>
      VisitTime(day: booking.day, hours: [toTashkent(booking.starts).hour]);

  @override
  State<BookingTimeForm> createState() => _BookingTimeFormState();
}

class _BookingTimeFormState extends State<BookingTimeForm> {
  late final _loader = SlotsLoader(() => loadBookingSlots(widget.booking.id));

  @override
  void dispose() {
    _loader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _loader,
    builder: (_, _) {
      final (day, first) = (widget.value.day, widget.value.hours.first);
      final form = VisitTimeForm(
        value: widget.value,
        // Не узнали, что дальше: остаётся окно, которое просил клиент.
        free: [first, ...?_loader.slots?.freeFrom(day, first + 3)],
        onChanged: widget.onChanged,
      );
      final booking = widget.booking;
      final spares = booking.freeSpares;
      if (spares.isEmpty) return form;
      Widget option(DateTime starts, DateTime ends, {String? note}) {
        final window = (dayOf(starts), toTashkent(starts).hour);
        return TimeOptionRow(
          starts: starts,
          ends: ends,
          note: note,
          inCard: false,
          selected: window == (day, first),
          onTap: () =>
              widget.onChanged(VisitTime(day: window.$1, hours: [window.$2])),
        );
      }

      final t = context.t;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xl,
        children: [
          AppField(
            label: t('spare.pick'),
            child: TimeOptions(
              selected:
                  spares.indexWhere((spare) => spare.window == (day, first)) +
                  (widget.onlySpare ? 0 : 1),
              children: [
                if (!widget.onlySpare)
                  option(booking.starts, booking.ends, note: t('spare.isMain')),
                for (final spare in spares) option(spare.starts, spare.ends),
              ],
            ),
          ),
          form,
        ],
      );
    },
  );
}
