/// Надёжность мастера: сколько заявок он берёт. Считает сервер, на звёзды
/// не влияет.
enum ReliabilityLevel {
  ok,

  /// Только предупреждение.
  warning,

  /// Ниже в каталоге и поиске.
  lowered,

  /// Новых заявок пока нет.
  paused,
}

/// Чем кончится отказ от заявки или молчание: сколько баллов прибавит и какой
/// станет уровень. [pauseDays]: на сколько дней пауза, если дойдёт до неё.
class AnswerCost {
  const AnswerCost({required this.cost, required this.level, this.pauseDays});

  final double cost;
  final ReliabilityLevel level;
  final int? pauseDays;
}

/// Что станет с заявкой, если мастер промолчит до конца срока.
enum SilenceResult {
  /// Закрепится за ним сама.
  accepted,

  /// Закроется.
  expired,

  /// Время достанется тому, кто просил раньше, а этой подберут другое.
  moving,

  /// Новое время выберет сам клиент.
  clientChooses,
}

/// Чем для мастера кончится молчание. [result] null: сервер новее приложения.
typedef Silence = ({SilenceResult? result, AnswerCost cost});

/// Как мастер отвечает на заявки и к чему это привело.
class Reliability {
  const Reliability({
    required this.level,
    required this.points,
    required this.total,
    required this.percent,
    required this.days,
    required this.nextPauseDays,
    this.pausedUntil,
    this.nextLevel,
    this.declinesLeft,
    this.levels = const [],
    this.acceptsOf10,
    this.events = const [],
  });

  final ReliabilityLevel level;

  /// Баллы за отказы. На паузе это то, с чем мастер на неё ушёл.
  final double points;

  /// Сколько заявок в счёте.
  final int total;

  /// Баллы к заявкам, %. Из-за неявок бывает и больше 100.
  final int percent;

  /// За сколько последних дней считаем.
  final int days;

  /// Сколько продлится следующая пауза.
  final int nextPauseDays;
  final DateTime? pausedUntil;

  /// Что дальше и через сколько отказов новым клиентам. null, если хуже
  /// некуда.
  final ReliabilityLevel? nextLevel;
  final int? declinesLeft;
  final List<LevelLimit> levels;

  /// То, что видит клиент. null, пока заявок мало.
  final int? acceptsOf10;

  /// Отказы и неявки, сначала новые.
  final List<ReliabilityEvent> events;
}

/// С каких баллов и с какой доли начинается уровень: нужно и то и другое.
class LevelLimit {
  const LevelLimit({
    required this.level,
    required this.points,
    required this.percent,
  });

  final ReliabilityLevel level;
  final double points;
  final int percent;
}

/// Что мастер сделал с заявкой.
enum ReliabilityKind {
  /// Отказ от заявки в зоне или чуть дальше.
  declined,

  /// Отказ за пределами зоны, он весит меньше.
  declinedFar,

  /// Договаривались о проезде, и мастер не ответил.
  silent,
  noShow,
}

/// Один ответ мастера и сколько баллов он стоил.
class ReliabilityEvent {
  const ReliabilityEvent({
    required this.bookingId,
    required this.kind,
    required this.points,
    required this.counted,
    required this.sameClient,
    required this.at,
    required this.clientName,
    required this.task,
  });

  final int bookingId;
  final ReliabilityKind kind;
  final double points;

  /// Идёт ли в счёт. Нет: этому клиенту уже отказывали ([sameClient])
  /// или это было до прошлой паузы.
  final bool counted;
  final bool sameClient;
  final DateTime at;

  /// Может быть пустым.
  final String clientName;
  final String task;
}
