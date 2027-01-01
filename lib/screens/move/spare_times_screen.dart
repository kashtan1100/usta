import 'dart:async';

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
import '../../widgets/slots_view.dart';
import '../../widgets/spare_times.dart';

/// Клиент отмечает, когда ещё ему удобно: несколько дней и окон. Макета нет.
///
/// Из формы заявки экран закрывается со списком, отправит его сама форма.
/// С [booking] сохраняет сам. Занятое выбрать нельзя, а что заняли, пока
/// выбирали, само пропадает из списка.
class SpareTimesScreen extends StatefulWidget {
  const SpareTimesScreen({
    super.key,
    required this.load,
    required this.main,
    this.initial = const [],
  }) : booking = null;

  /// Для уже отправленной заявки.
  SpareTimesScreen.booking(Booking this.booking, {super.key})
    : load = (() => loadBookingSlots(booking.id)),
      main = (booking.day, toTashkent(booking.starts).hour),
      initial = [for (final spare in booking.freeSpares) spare.window];

  final Booking? booking;
  final Future<FreeSlots> Function() load;

  /// Главное время: запасным его не сделать.
  final (DateTime, int) main;
  final List<(DateTime, int)> initial;

  @override
  State<SpareTimesScreen> createState() => _SpareTimesScreenState();
}

class _SpareTimesScreenState extends State<SpareTimesScreen> {
  late final _loader = SlotsLoader(widget.load);
  late final _picked = {...widget.initial};

  /// Сразу день главного времени: чаще всего удобно и в соседние часы.
  late DateTime? _day = widget.main.$1;
  bool _sending = false;

  @override
  void dispose() {
    _loader.dispose();
    super.dispose();
  }

  List<(DateTime, int)> get _windows => sortedWindows(
    _picked.where(
      (window) => _loader.slots?.isFree(window.$1, window.$2) ?? true,
    ),
  );

  void _toggle((DateTime, int) window) => setState(
    () =>
        _picked.contains(window) ? _picked.remove(window) : _picked.add(window),
  );

  Future<void> _done() async {
    if (_sending) return;
    final navigator = Navigator.of(context);
    final t = context.t;
    final windows = _windows;
    final booking = widget.booking;
    if (booking == null) {
      navigator.pop(windows);
      return;
    }
    setState(() => _sending = true);
    try {
      await bookings.setSpares(booking, windows);
      if (!mounted) return;
      navigator.pop();
      showAppMessage(navigator.context, t('spare.saved'));
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.code != ApiException.offline) unawaited(bookings.load());
      // Мастер успел ответить: менять уже нечего.
      if (const {'bookingChanged', 'requestExpired'}.contains(error.code)) {
        navigator.pop();
        showAppMessage(navigator.context, t.error(error));
        return;
      }
      setState(() => _sending = false);
      showAppMessage(context, t.error(error));
      unawaited(_loader.load());
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _loader,
    builder: (context, _) {
      final t = context.t;
      final slots = _loader.slots;
      final day = _day;
      final windows = _windows;
      final isEmpty = SlotsPlaceholder.isNeeded(_loader);
      final isFull = slots != null && windows.length >= slots.spareMax;
      final price = widget.booking?.agreedPrice;
      return AppPage(
        title: t('spare.can'),
        gap: 24,
        bottom: AppButton(
          label: t(widget.booking == null ? 'move.add' : 'common.save'),
          loading: _sending,
          onPressed: slots == null ? null : _done,
        ),
        children: [
          Text(t('spare.hint'), style: context.text.body),
          if (price != null)
            Text(
              t('move.choosePay', {'price': t.sum(price)}),
              style: context.text.body,
            ),
          if (slots == null || isEmpty)
            SlotsPlaceholder(_loader)
          else ...[
            AppField(
              label: t('order.when'),
              child: AppCalendar(
                first: slots.from,
                last: slots.to,
                isEnabled: slots.days.containsKey,
                isBusy: slots.isFull,
                isMarked: (day) => windows.any((window) => window.$1 == day),
                isSelected: (value) => value == day,
                onTap: (day) => setState(() => _day = day),
              ),
            ),
            if (day != null)
              AppField(
                label: '${t('order.time')}, ${t.fullDay(day).toLowerCase()}',
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final hour in windowHours)
                      _chip(slots, (day, hour), windows, isFull: isFull),
                  ],
                ),
              ),
          ],
          if (windows.isNotEmpty)
            AppField(
              label: t('spare.mine'),
              child: SpareList(windows: windows, onRemove: _toggle),
            ),
          if (isFull)
            Text(
              t('spare.full', {'count': slots.spareMax}),
              style: context.text.caption,
            ),
        ],
      );
    },
  );

  Widget _chip(
    FreeSlots slots,
    (DateTime, int) window,
    List<(DateTime, int)> windows, {
    required bool isFull,
  }) {
    final (day, hour) = window;
    final selected = windows.contains(window);
    return AppChip(
      label: windowLabel(hour),
      icon: selected ? AppIcons.check : null,
      selected: selected,
      busy: slots.isBusy(day, hour),
      onTap:
          slots.isFree(day, hour) &&
              window != widget.main &&
              (selected || !isFull)
          ? () => _toggle(window)
          : null,
    );
  }
}
