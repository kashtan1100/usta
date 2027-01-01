import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../data/schedule.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/slots_view.dart';
import '../../widgets/visit_time_form.dart';
import '../search/search_screen.dart';

/// Другое время для заявки в переносе. Макета нет.
///
/// Клиент выбирает день и окно и сразу отправляет их мастеру. Мастер
/// собирает вариант для клиента: ещё и на сколько окон, и во сколько
/// приедет. Экран закрывается с ответом [VisitTime], отправляет его тот,
/// кто открыл.
class PickTimeScreen extends StatefulWidget {
  const PickTimeScreen(this.booking, {super.key, this.initial});

  final Booking booking;

  /// Вариант, который мастер меняет.
  final VisitTime? initial;

  @override
  State<PickTimeScreen> createState() => _PickTimeScreenState();
}

class _PickTimeScreenState extends State<PickTimeScreen> {
  late final _loader = SlotsLoader(() => loadBookingSlots(widget.booking.id));
  final _dayKey = GlobalKey();
  final _timeKey = GlobalKey();
  late DateTime? _day = widget.initial?.day;
  late int? _pickedHour = widget.initial?.hours.first;
  late VisitTime? _visit = widget.initial;
  bool _showErrors = false;
  bool _sending = false;

  FreeSlots? get _slots => _loader.slots;
  bool get _toMe => widget.booking.toMe;

  /// null, если окно успели занять.
  int? get _hour =>
      _slots?.isFree(_day, _pickedHour) ?? false ? _pickedHour : null;

  @override
  void dispose() {
    _loader.dispose();
    super.dispose();
  }

  void _pick({DateTime? day, int? hour}) => setState(() {
    _day = day ?? _day;
    _pickedHour = hour ?? _pickedHour;
    final (newDay, newHour) = (_day, _hour);
    // Другое окно: прежние часы к нему не подходят.
    _visit = newDay == null || newHour == null
        ? null
        : VisitTime(day: newDay, hours: [newHour]);
  });

  void _done() {
    final (day, hour) = (_day, _hour);
    if (day == null || hour == null) {
      setState(() => _showErrors = true);
      scrollToField(_slots?.days[day] == null ? _dayKey : _timeKey);
      return;
    }
    if (!_toMe) {
      unawaited(_send(day, hour));
      return;
    }
    Navigator.of(context).pop(_visit ?? VisitTime(day: day, hours: [hour]));
  }

  Future<void> _send(DateTime day, int hour) async {
    if (_sending) return;
    final t = context.t;
    final navigator = Navigator.of(context);
    final booking = bookings.byId(widget.booking.id) ?? widget.booking;
    if (booking.agreedPrice case final price?) {
      final agreed = await showAppConfirm(
        context,
        title: t('travel.payTitle', {'price': t.sum(price)}),
        text: t('move.choosePay', {'price': t.sum(price)}),
        confirmLabel: t('move.send'),
        cancelLabel: t('common.back'),
        isDanger: false,
      );
      if (!agreed || !mounted) return;
    }
    setState(() => _sending = true);
    try {
      await bookings.choose(booking, day, hour);
      if (!mounted) return;
      navigator.pop();
      showAppMessage(navigator.context, t('move.sent'));
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAppMessage(context, t.error(error));
      unawaited(_loader.load());
      if (error.code != ApiException.offline) unawaited(bookings.load());
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _loader,
    builder: (context, _) {
      final t = context.t;
      final slots = _slots;
      final (day, hour) = (_day, _hour);
      final isEmpty = SlotsPlaceholder.isNeeded(_loader);
      return AppPage(
        title: t(_toMe ? 'move.addTitle' : 'move.chooseTitle'),
        gap: 24,
        bottom: AppButton(
          label: t(_toMe ? 'move.add' : 'move.send'),
          loading: _sending,
          onPressed: isEmpty ? null : _done,
        ),
        children: [
          Text(
            t(_toMe ? 'move.wantedToMe' : 'move.wantedMine', {
              'name': t.clientName(widget.booking),
              'time': t.bookingWhen(widget.booking, inside: true),
            }),
            style: context.text.body,
          ),
          if (slots == null || isEmpty)
            SlotsPlaceholder(
              _loader,
              onFindMaster: _toMe
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SearchScreen(),
                      ),
                    ),
            )
          else ...[
            AppField(
              key: _dayKey,
              label: t('order.when'),
              errorText: _showErrors && slots.days[day] == null
                  ? t('order.whenError')
                  : null,
              child: SlotCalendar(
                slots: slots,
                day: day,
                onTap: (day) => _pick(day: day),
              ),
            ),
            AppField(
              key: _timeKey,
              label: t('order.time'),
              errorText: _showErrors && hour == null
                  ? t('order.timeError')
                  : null,
              child: SlotWindows(
                slots: slots,
                day: day,
                hour: day == null ? _pickedHour : hour,
                onTap: (hour) => _pick(hour: hour),
              ),
            ),
            if (day != null && hour != null)
              if (_toMe)
                VisitTimeForm(
                  value: _visit ?? VisitTime(day: day, hours: [hour]),
                  free: slots.freeFrom(day, hour),
                  onChanged: (visit) => setState(() => _visit = visit),
                )
              else
                Text(t('move.sendHint'), style: context.text.caption),
          ],
        ],
      );
    },
  );
}
