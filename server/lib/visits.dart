import 'db.dart';
import 'http.dart';
import 'schedule.dart';

/// Правила записи: кто, что и когда может с ней сделать. Здесь только
/// решения, базу меняет `bookings.dart`.

const sides = {'client', 'master'};

/// Что можно сделать с записью. [path] это и адрес, и имя для приложения.
enum BookingAction {
  accept({'master'}),
  decline({'master'}),
  cancel({'client'}),

  /// Мастер ввёл код клиента.
  arrive({'master'}),

  /// Работа закончена.
  finish({'master', 'client'}),
  noShow({'client'}, 'no-show'),

  /// Мастер не согласен с неявкой.
  dispute({'master'}),
  review({'client'});

  const BookingAction(this.actors, [this._path]);

  final Set<String> actors;
  final String? _path;

  String get path => _path ?? name;
}

/// Запись глазами одного участника и сроки из `settings`.
///
/// В [row] нужны колонки из [visitColumns] и `side`.
class Visit {
  Visit(this.row, this._settings);

  final Row row;
  final Settings _settings;

  String get side => row['side'] as String;
  String get status => row['status'] as String;
  bool get auto => row['auto_accepted'] as bool;
  bool get hasDispute => row['has_dispute'] as bool;
  bool get hasReview => row['has_review'] as bool;
  DateTime get starts => row['starts_at'] as DateTime;
  DateTime get ends => row['ends_at'] as DateTime;
  DateTime? get lockedUntil => row['code_locked_until'] as DateTime?;
  DateTime? get _noShowAt => row['no_show_at'] as DateTime?;
  DateTime? get _finishedAt => row['finished_at'] as DateTime?;

  Duration _minutes(String key) => Duration(minutes: _settings[key]);

  /// Раньше код не принимаем: приход нельзя отметить накануне.
  DateTime get arriveFrom => starts.subtract(_minutes('early_minutes'));

  /// Включительно: позже это уже опоздание.
  DateTime get onTimeUntil => ends.add(_minutes('late_minutes'));
  DateTime get noShowFrom => ends.add(_minutes('no_show_minutes'));
  DateTime? get disputeBy =>
      _noShowAt?.add(Duration(hours: _settings['dispute_hours']));
  DateTime? get reviewBy =>
      _finishedAt?.add(Duration(days: _settings['review_days']));

  /// Отмена, из-за которой мастер уже не успеет найти другую работу.
  bool isLateCancel(DateTime now) =>
      status == 'accepted' &&
      !now.isBefore(starts.subtract(_minutes('late_cancel_minutes')));

  /// Это уже сделано: нажали дважды или повторили после обрыва связи.
  bool isRepeat(BookingAction action) => switch (action) {
    BookingAction.accept => status == 'accepted' && !auto,
    BookingAction.decline => status == 'declined',
    BookingAction.cancel => status == 'cancelled',
    BookingAction.arrive => status == 'working',
    BookingAction.finish => status == 'done',
    BookingAction.noShow => status == 'no_show',
    BookingAction.dispute => hasDispute,
    BookingAction.review => hasReview,
  };

  /// Почему сейчас нельзя. null: можно.
  ApiError? refusal(BookingAction action, DateTime now) {
    const changed = ApiError(409, 'bookingChanged');
    if (!action.actors.contains(side)) return ApiError.notFound;
    switch (action) {
      case BookingAction.accept || BookingAction.decline:
        if (auto) return const ApiError(409, 'answerExpired');
        return status == 'pending' ? null : changed;
      case BookingAction.cancel:
        if (status != 'pending' && status != 'accepted') return changed;
        // Окно закончилось: теперь можно только сказать, как всё прошло.
        return now.isBefore(ends) ? null : const ApiError(409, 'cancelClosed');
      case BookingAction.arrive:
        if (status != 'accepted') return changed;
        if (now.isBefore(arriveFrom)) return const ApiError(409, 'codeEarly');
        final locked = lockedUntil;
        return locked != null && now.isBefore(locked)
            ? ApiError(429, 'codeLocked', {'wait': _seconds(now, locked)})
            : null;
      case BookingAction.finish:
        if (status == 'working') return null;
        if (status != 'accepted') return changed;
        // Мастер кода не ввёл. Без него закрыть работу может только клиент
        // и только после окна: иначе опоздавший просто не вводил бы код,
        // и отзыв о нём было бы не оставить.
        if (side == 'master') return const ApiError(409, 'codeFirst');
        return now.isBefore(ends) ? const ApiError(409, 'finishEarly') : null;
      case BookingAction.noShow:
        if (status == 'working' || status == 'done') {
          return const ApiError(409, 'masterCame');
        }
        if (status != 'accepted') return changed;
        return now.isBefore(noShowFrom)
            ? const ApiError(409, 'noShowEarly')
            : null;
      case BookingAction.dispute:
        if (status != 'no_show' || hasDispute) return changed;
        return now.isAfter(disputeBy!)
            ? const ApiError(409, 'disputeClosed')
            : null;
      case BookingAction.review:
        if (hasReview) return const ApiError(409, 'reviewExists');
        if (status != 'done') return const ApiError(409, 'notDone');
        return now.isAfter(reviewBy!)
            ? const ApiError(409, 'reviewClosed')
            : null;
    }
  }

  /// Что участник может сделать прямо сейчас: по этому приложение
  /// показывает кнопки. На паузе после неверных кодов поле остаётся.
  List<String> actions(DateTime now) => [
    for (final action in BookingAction.values)
      if (refusal(action, now) case null || ApiError(code: 'codeLocked'))
        action.path,
  ];
}

int _seconds(DateTime now, DateTime until) =>
    (until.difference(now).inMilliseconds / 1000).ceil();

/// Колонки для [Visit]. В запросе запись называется `b`.
const visitColumns = '''
  b.status, b.auto_accepted, b.starts_at, b.ends_at, b.code_locked_until,
  b.no_show_at, b.finished_at,
  EXISTS (SELECT 1 FROM disputes WHERE booking_id = b.id) AS has_dispute,
  EXISTS (SELECT 1 FROM reviews WHERE booking_id = b.id) AS has_review''';
