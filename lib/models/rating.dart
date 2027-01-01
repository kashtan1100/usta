/// Из чего складывается рейтинг мастера. Считает сервер.
class MasterStats {
  const MasterStats({
    this.done = 0,
    this.onTime = 0,
    this.late = 0,
    this.noShow = 0,
    this.noAnswer = 0,
    this.openDisputes = 0,
  });

  /// Законченные работы по записям.
  final int done;
  final int onTime;
  final int late;
  final int noShow;

  /// Не ответил на заявку вовремя.
  final int noAnswer;

  /// Неявки, с которыми мастер не согласен. Пока не решены, не считаются.
  final int openDisputes;

  bool get isEmpty =>
      done + onTime + late + noShow + noAnswer + openDisputes == 0;
}

/// Одно событие, которое могло повлиять на рейтинг.
class RatingEvent {
  const RatingEvent({
    required this.bookingId,
    required this.kind,
    required this.about,
    required this.stars,
    required this.at,
    required this.clientName,
    required this.counted,
    this.disputed = false,
    this.masterWon,
    this.delta,
    this.multiplier,
  });

  final int bookingId;

  /// `review`, `on_time`, `late`... Новое правило может появиться на сервере
  /// раньше, чем в приложении, тогда показываем [about].
  final String kind;
  final String about;

  /// Оценка, с которой событие идёт в рейтинг.
  final double? stars;
  final DateTime at;

  /// Может быть пустым.
  final String clientName;

  /// Влияет ли на рейтинг сейчас.
  final bool counted;
  final bool disputed;

  /// Чем закончился спор. null, пока не решён.
  final bool? masterWon;

  /// На сколько рейтинг из-за этого выше или ниже.
  final double? delta;

  /// Во сколько раз отзыв весит больше или меньше обычного: зависит от суммы
  /// заказа. null у остальных событий.
  final double? multiplier;
}
