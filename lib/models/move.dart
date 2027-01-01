import 'package:flutter/foundation.dart';

/// Почему заявке подбирают другое время.
enum MoveReason {
  /// Мастер принял на него другого клиента.
  taken,

  /// Мастер закрыл его в расписании.
  schedule,
}

/// Заявка, которой подбирают другое время: его предлагает мастер или
/// выбирает сам клиент. Какие кнопки показать, говорит сервер.
class Move {
  const Move({
    required this.reason,
    required this.silent,
    required this.masterTurn,
    required this.roundsLeft,
    this.options = const [],
    this.suggested = const [],
  });

  final MoveReason reason;

  /// Мастер вовремя ничего не предложил.
  final bool silent;

  /// Ждём мастера. false: решает клиент.
  final bool masterTurn;

  /// Сколько раз мастер ещё может предложить время.
  final int roundsLeft;

  /// Что предложил мастер. Часть могли уже занять.
  final List<MoveOption> options;

  /// Ближайшее свободное время: подсказка мастеру, пока его очередь.
  final List<MoveTime> suggested;

  List<MoveOption> get free => [
    for (final option in options)
      if (option.isFree) option,
  ];
}

class MoveOption {
  const MoveOption({
    required this.id,
    required this.starts,
    required this.ends,
    required this.isFree,
    this.arriveAt,
  });

  final int id;
  final DateTime starts;
  final DateTime ends;

  /// Примерно во сколько приедет. null: мастер не уточнил.
  final DateTime? arriveAt;
  final bool isFree;
}

typedef MoveTime = ({DateTime starts, DateTime ends});

/// Когда мастер приедет: окна подряд и примерный час, «10:30», внутри первого.
/// Одинаковые равны.
@immutable
class VisitTime {
  const VisitTime({required this.day, required this.hours, this.arriveAt});

  final DateTime day;
  final List<int> hours;

  /// null: мастер не уточнил.
  final String? arriveAt;

  @override
  bool operator ==(Object other) =>
      other is VisitTime &&
      other.day == day &&
      listEquals(other.hours, hours) &&
      other.arriveAt == arriveAt;

  @override
  int get hashCode => Object.hash(day, Object.hashAll(hours), arriveAt);
}
