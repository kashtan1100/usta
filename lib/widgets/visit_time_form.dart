import 'package:flutter/material.dart';

import '../data/schedule.dart';
import '../l10n/translations.dart';
import '../models/booking.dart';
import '../models/schedule.dart';
import '../ui_kit/ui_kit.dart';
import 'slots_view.dart';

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
/// клиент. Сама узнаёт, сколько окон подряд свободно.
class BookingTimeForm extends StatefulWidget {
  const BookingTimeForm({
    super.key,
    required this.booking,
    required this.value,
    required this.onChanged,
  });

  final Booking booking;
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
      final first = widget.value.hours.first;
      return VisitTimeForm(
        value: widget.value,
        // Не узнали, что дальше: остаётся окно, которое просил клиент.
        free: [first, ...?_loader.slots?.freeFrom(widget.value.day, first + 3)],
        onChanged: widget.onChanged,
      );
    },
  );
}
