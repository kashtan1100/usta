import 'dart:async';

import 'package:flutter/material.dart';

import '../data/api.dart';
import '../l10n/booking_labels.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../models/schedule.dart';
import '../ui_kit/ui_kit.dart';

/// Свободное время мастера для формы. Обновляет его раз в минуту: пока
/// человек выбирает, окно могут занять. Форма закрылась: `dispose()`.
class SlotsLoader extends ChangeNotifier {
  SlotsLoader(this._load) {
    load();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => load());
  }

  final Future<FreeSlots> Function() _load;
  late final Timer _timer;
  bool _isDisposed = false;

  /// null, пока не загрузили. Не обновилось: остаётся прежнее, занятое
  /// время не пропустит сервер.
  FreeSlots? slots;
  ApiException? error;

  Future<void> load() async {
    if (error != null) {
      error = null;
      notifyListeners();
    }
    FreeSlots? loaded;
    ApiException? failure;
    try {
      loaded = await _load();
    } on ApiException catch (error) {
      failure = error;
    }
    if (_isDisposed) return;
    slots = loaded ?? slots;
    error = failure;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _timer.cancel();
    super.dispose();
  }
}

/// Вместо дней и окон, пока выбирать не из чего: загрузка, нет связи или
/// свободного времени нет. Заняты все дни: они так и видны, красные.
class SlotsPlaceholder extends StatelessWidget {
  const SlotsPlaceholder(this.loader, {super.key, this.onFindMaster});

  final SlotsLoader loader;

  /// Посмотреть других мастеров. null: предлагать незачем.
  final VoidCallback? onFindMaster;

  /// Нужен ли он сейчас.
  static bool isNeeded(SlotsLoader loader) =>
      loader.slots?.days.isEmpty ?? true;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final slots = loader.slots;
    final error = loader.error;
    final onFindMaster = this.onFindMaster;
    if (slots == null) {
      return error == null
          ? AppLoading(label: t('common.loading'))
          : AppEmpty(
              icon: AppIcons.offline,
              title: t('order.slotsError'),
              hint: t.error(error),
              action: AppButton(
                label: t('common.retry'),
                kind: AppButtonKind.secondary,
                onPressed: loader.load,
              ),
            );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppEmpty(
          icon: AppIcons.calendar,
          title: t(
            slots.pausedUntil != null
                ? 'order.paused'
                : slots.isAllBusy
                ? 'order.allBusy'
                : 'order.noSlots',
          ),
          hint: switch (slots.pausedUntil) {
            final until? => t('order.pausedHint', {'time': t.deadline(until)}),
            null when onFindMaster == null => t('order.noSlotsToMe'),
            null => t(slots.isAllBusy ? 'order.noSlotsHint' : 'order.noWork'),
          },
          action: onFindMaster == null
              ? null
              : AppButton(
                  label: t('order.otherMasters'),
                  onPressed: onFindMaster,
                ),
        ),
        if (slots.isAllBusy)
          SlotCalendar(slots: slots, day: null, onTap: (_) {}),
      ],
    );
  }
}

/// День визита: свободные можно выбрать, занятые полностью красные,
/// остальные серые.
class SlotCalendar extends StatelessWidget {
  const SlotCalendar({
    super.key,
    required this.slots,
    required this.day,
    required this.onTap,
  });

  final FreeSlots slots;
  final DateTime? day;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) => AppCalendar(
    first: slots.from,
    last: slots.to,
    isEnabled: slots.days.containsKey,
    isBusy: slots.isFull,
    isSelected: (value) => value == day,
    onTap: onTap,
  );
}

/// Окна дня: занятые красные. Под ними, сколько людей уже просят выбранное.
class SlotWindows extends StatelessWidget {
  const SlotWindows({
    super.key,
    required this.slots,
    required this.day,
    required this.hour,
    required this.onTap,
  });

  final FreeSlots slots;

  /// null: ещё не выбрали, и занятых окон не видно.
  final DateTime? day;
  final int? hour;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final day = this.day;
    final wanted = slots.wanted[(day, hour)] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.md,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final value in windowHours)
              AppChip(
                label: windowLabel(value),
                selected: value == hour,
                busy: slots.isBusy(day, value),
                onTap: day == null || slots.isFree(day, value)
                    ? () => onTap(value)
                    : null,
              ),
          ],
        ),
        if (wanted > 0)
          Text(
            context.t('order.wanted', {'count': wanted}),
            style: context.text.captionStrong,
          ),
      ],
    );
  }
}
