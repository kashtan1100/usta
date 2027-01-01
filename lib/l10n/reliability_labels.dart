import '../models/booking.dart';
import '../models/reliability.dart';
import '../ui_kit/components/app_badges.dart';
import 'booking_labels.dart';
import 'translations.dart';

/// Надёжность мастера словами. Чем кончится отказ, считает сервер.
extension ReliabilityLabels on Translations {
  /// Уровень мастера словами.
  String reliabilityLevel(ReliabilityLevel level) => this(switch (level) {
    ReliabilityLevel.ok => 'reliability.isOk',
    ReliabilityLevel.warning => 'reliability.isWarning',
    ReliabilityLevel.lowered => 'reliability.isLowered',
    ReliabilityLevel.paused => 'reliability.isPaused',
  });

  /// Самое важное одной строкой: до какого времени пауза или сколько отказов
  /// осталось до следующего уровня.
  String reliabilitySummary(Reliability reliability) {
    if (reliability.pausedUntil case final until?) {
      return this('reliability.pausedUntil', {'time': deadline(until)});
    }
    final effect = _effect(
      reliability.nextLevel,
      pauseDays: reliability.nextPauseDays,
    );
    final left = reliability.declinesLeft;
    return effect == null || left == null
        ? this('reliability.hint')
        : this('reliability.next', {
            'more': this('reliability.more', {'count': left}),
            'effect': effect,
          });
  }

  /// «После отказа новых заявок не будет 3 дня». null, если отказ пока
  /// ничего не меняет.
  String? declineEffect(AnswerCost cost) =>
      _answerEffect(cost, 'reliability.afterDecline');

  /// То же про молчание.
  String? silenceEffect(Booking booking) => switch (booking.silence) {
    final silence? => _answerEffect(silence.cost, 'reliability.afterSilence'),
    null => null,
  };

  String? _answerEffect(AnswerCost cost, String key) {
    if (cost.cost == 0) return null;
    final effect = _effect(cost.level, pauseDays: cost.pauseDays);
    return effect == null ? null : this(key, {'effect': effect});
  }

  /// Что будет на этом уровне, с маленькой буквы: продолжение фразы.
  String? _effect(ReliabilityLevel? level, {int? pauseDays}) => switch (level) {
    ReliabilityLevel.warning => this('reliability.effectWarning'),
    ReliabilityLevel.lowered => this('reliability.effectLowered'),
    ReliabilityLevel.paused when pauseDays != null => this(
      'reliability.effectPaused',
      {
        'days': this('common.days', {'count': pauseDays}),
      },
    ),
    _ => null,
  };
}

extension ReliabilityTone on ReliabilityLevel {
  /// Красного нет: мастера предупреждаем, а не ругаем.
  AppStatusTone get tone =>
      this == ReliabilityLevel.ok ? AppStatusTone.good : AppStatusTone.waiting;
}
