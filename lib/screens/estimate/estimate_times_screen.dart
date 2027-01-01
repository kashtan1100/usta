import 'package:flutter/material.dart';

import '../../data/schedule.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/slots_view.dart';

/// Мастер сам отмечает дни и окна для работы по смете. Макета нет.
/// Закрывается с выбранным, пусто: пусть подбирает сервер.
class EstimateTimesScreen extends StatefulWidget {
  const EstimateTimesScreen(this.booking, {super.key, required this.initial});

  final Booking booking;
  final Map<DateTime, List<int>> initial;

  @override
  State<EstimateTimesScreen> createState() => _EstimateTimesScreenState();
}

class _EstimateTimesScreenState extends State<EstimateTimesScreen> {
  late final _loader = SlotsLoader(() => loadBookingSlots(widget.booking.id));
  late final _picked = {
    for (final MapEntry(key: day, value: hours) in widget.initial.entries)
      for (final hour in hours) (day, hour),
  };
  late DateTime? _day = sortedWindows(_picked).firstOrNull?.$1;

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
    final result = <DateTime, List<int>>{};
    for (final (day, hour) in _free(slots)) {
      (result[day] ??= []).add(hour);
    }
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _loader,
    builder: (context, _) {
      final t = context.t;
      final slots = _loader.slots;
      final isEmpty = SlotsPlaceholder.isNeeded(_loader);
      final day = _day;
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
            AppCalendar(
              first: slots.from,
              last: slots.to,
              isEnabled: slots.days.containsKey,
              isBusy: slots.isFull,
              isSelected: (value) => value == day,
              isMarked: (value) => picked.any((window) => window.$1 == value),
              onTap: (value) => setState(() => _day = value),
            ),
            if (day != null)
              AppField(
                label: t.fullDay(day),
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final hour in windowHours)
                      AppChip(
                        label: windowLabel(hour),
                        selected: picked.contains((day, hour)),
                        busy: slots.isBusy(day, hour),
                        onTap: slots.isFree(day, hour)
                            ? () => setState(
                                () => _picked.remove((day, hour))
                                    ? null
                                    : _picked.add((day, hour)),
                              )
                            : null,
                      ),
                  ],
                ),
              ),
            Text(
              t('estimate.timesCount', {'count': picked.length}),
              style: context.text.captionStrong,
            ),
          ],
        ],
      );
    },
  );
}
