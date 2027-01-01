import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../data/schedule.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_card.dart';

/// Календарь записей: точка у дней, когда кто-то приходит или приходил,
/// под ним записи выбранного дня. У мастера дни, занятые полностью, красные.
///
/// Свежие записи берёт из [bookings], остальные месяца загружает сам.
class JournalCalendar extends StatefulWidget {
  const JournalCalendar({super.key, required this.toMe, required this.onOpen});

  final bool toMe;
  final ValueChanged<Booking> onOpen;

  @override
  State<JournalCalendar> createState() => _JournalCalendarState();
}

class _JournalCalendarState extends State<JournalCalendar> {
  final _today = dayOf(DateTime.now());
  late DateTime _month = DateTime.utc(_today.year, _today.month);

  final _months = <DateTime, BookingMonth>{};
  ApiException? _error;
  DateTime? _day;

  /// Дни, в которых у мастера заняты все окна.
  Set<DateTime> _full = const {};

  /// Принятые записи, для которых [_full] уже посчитали.
  Set<(int, DateTime)>? _busyFor;

  @override
  void initState() {
    super.initState();
    _load();
    _loadFull();
  }

  @override
  void didUpdateWidget(JournalCalendar old) {
    super.didUpdateWidget(old);
    _loadFull();
  }

  /// Считает их сервер: рабочие окна знает он. Заново спрашиваем, только
  /// когда принятых записей стало больше или меньше.
  Future<void> _loadFull() async {
    if (!widget.toMe) return;
    final busy = {
      for (final booking in bookings.list ?? const <Booking>[])
        if (booking.toMe && booking.status == BookingStatus.accepted)
          (booking.id, booking.ends),
    };
    if (setEquals(busy, _busyFor)) return;
    _busyFor = busy;
    try {
      final schedule = await loadSchedule();
      if (mounted) setState(() => _full = schedule.fullDays);
    } on ApiException {
      // Записи в календаре видны и без этого.
      _busyFor = null;
    }
  }

  Future<void> _load() async {
    final month = _month;
    try {
      final loaded = await bookings.loadMonth(month, toMe: widget.toMe);
      if (!mounted) return;
      setState(() {
        _months[month] = loaded;
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  void _show(DateTime month) {
    setState(() {
      _month = month;
      _day = null;
    });
    _load();
  }

  /// Дни и записи. Свежая запись важнее той, что загрузили раньше.
  Map<DateTime, List<Booking>> get _days {
    final byId = {
      for (final month in _months.values)
        for (final booking in month.items) booking.id: booking,
      for (final booking in bookings.list ?? const <Booking>[])
        if (booking.toMe == widget.toMe) booking.id: booking,
    };
    final days = <DateTime, List<Booking>>{};
    for (final booking in byId.values) {
      (days[booking.day] ??= []).add(booking);
    }
    for (final day in days.values) {
      day.sort((a, b) => a.starts.compareTo(b.starts));
    }
    return days;
  }

  /// Листать есть смысл от первой записи до последней,
  /// но не меньше чем на два месяца вперёд: туда можно записаться.
  (DateTime, DateTime) get _range {
    var first = _today;
    var last = _today.add(const Duration(days: 60));
    for (final month in _months.values) {
      if (month.first case final day? when day.isBefore(first)) first = day;
      if (month.last case final day? when day.isAfter(last)) last = day;
    }
    return (
      DateTime.utc(first.year, first.month),
      DateTime.utc(last.year, last.month + 1, 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final days = _days;
    final day = _day;
    final (first, last) = _range;
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        AppCalendar(
          first: first,
          last: last,
          month: _month,
          today: _today,
          onMonthChanged: _show,
          isEnabled: (_) => true,
          isSelected: (value) => value == day,
          isBusy: widget.toMe ? _full.contains : null,
          isMarked: (value) =>
              days[value]?.any((booking) => booking.isVisit) ?? false,
          onTap: (value) => setState(() => _day = value == _day ? null : value),
        ),
        if (error != null && !_months.containsKey(_month)) ...[
          AppErrorText('${t('booking.calendarError')}. ${t.error(error)}'),
          AppButton(
            label: t('common.retry'),
            kind: AppButtonKind.secondary,
            onPressed: () => unawaited(_load()),
          ),
        ],
        if (day != null) ...[
          Text(t.fullDay(day), style: context.text.name),
          for (final booking in days[day] ?? const <Booking>[])
            BookingCard(
              key: ValueKey('day ${booking.id}'),
              booking: booking,
              onTap: () => widget.onOpen(booking),
            ),
          if (days[day] == null)
            Text(t('booking.dayEmpty'), style: context.text.caption),
        ],
      ],
    );
  }
}
