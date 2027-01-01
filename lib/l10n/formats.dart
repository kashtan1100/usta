import 'package:intl/intl.dart';

import 'translations.dart';

/// Сколько цифр в номере после +998.
const phoneLength = 9;

/// Числа, цены и сроки в том виде, как они показаны в макетах.
extension Formats on Translations {
  /// В библиотеке узбекские «ming» и «mln» только латиницей.
  String _compact(int value) {
    final text = NumberFormat.compact(locale: formatLocale).format(value);
    return formatLocale == 'uz_Cyrl'
        ? text
              .replaceAll('ming', 'минг')
              .replaceAll('mln', 'млн')
              .replaceAll('mlrd', 'млрд')
        : text;
  }

  /// 4.9 → «4,9»
  String rating(double value) =>
      NumberFormat('0.0', formatLocale).format(value);

  /// Баллы надёжности: 3 → «3», 3.5 → «3,5».
  String points(double value) =>
      NumberFormat('0.##', formatLocale).format(value);

  /// На сколько изменился рейтинг: 0.12 → «+0,12», −0.5 → «−0,50».
  String ratingDelta(double value) =>
      '${value < 0 ? '−' : '+'}'
      '${NumberFormat('0.00', formatLocale).format(value.abs())}';

  /// 350000 → «350 000», 4200000 → «4,2 млн»
  String amount(int value) {
    return value >= 1000000 ? _compact(value) : number(value);
  }

  /// 1500000 → «1 500 000 сум», всегда целиком: столько и спишется.
  String sum(int value) => this('common.price', {'price': number(value)});

  /// 1500000 → «1 500 000», всегда целиком. Для полей ввода.
  String number(int value) =>
      NumberFormat.decimalPattern(formatLocale).format(value);

  /// 500000 → «500 тыс.», 1500000 → «1,5 млн». Для чипов.
  /// Если коротко точно не записать, остаётся целиком: «123 456».
  String shortAmount(int value) => RegExp(r'^\d{1,3}0*$').hasMatch('$value')
      ? _compact(value)
      : number(value);

  /// 901234567 → «+998 90 123 45 67»
  String phone(String digits) => '+998 ${localPhone(digits)}';

  /// 901234567 → «90 123 45 67», неполный номер тоже: «90 12».
  String localPhone(String digits) {
    final text = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 5 || i == 7) text.write(' ');
      text.write(digits[i]);
    }
    return '$text';
  }

  /// 42 секунды → «0:42», с [padded] «00:42».
  String clock(Duration value, {bool padded = false}) =>
      '${'${value.inMinutes}'.padLeft(padded ? 2 : 1, '0')}:'
      '${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  /// Размер круга на карте: 5 → «5 км», 2.5 → «2,5 км».
  String kilometers(double value) => this('common.kilometers', {
    'count': NumberFormat('0.#', formatLocale).format(value),
  });

  /// Точнее километра расстояния не знаем: «≈ 3 км», «меньше 1 км».
  String distance(double kilometers) => kilometers < 1
      ? this('common.kmLess')
      : this('common.km', {'count': number(kilometers.round())});

  /// Насколько неточно место, вверх: 230 → «300 м», 2400 → «3 км».
  String accuracy(double meters) => meters <= 900
      ? this('common.meters', {'count': (meters / 100).ceil() * 100})
      : this('common.kilometers', {'count': number((meters / 1000).ceil())});

  /// Меньше суток показываем в часах, иначе в днях.
  String term(Duration value) => value.inDays > 0
      ? this('common.days', {'count': value.inDays})
      : this('common.hours', {'count': value.inHours});

  /// Сколько займёт работа: 90 → «1 ч 30 мин», 30 → «30 мин».
  String workMinutes(int minutes) => [
    if (minutes >= 60)
      this('common.hoursShort', {'count': number(minutes ~/ 60)}),
    if (minutes % 60 > 0 || minutes == 0)
      this('common.minutesShort', {'count': minutes % 60}),
  ].join(' ');

  /// Комиссия: 100 → «1», 150 → «1,5». Знак процента стоит в тексте.
  String percent(int bps) =>
      NumberFormat('0.##', formatLocale).format(bps / 100);

  /// «14:32»
  String time(DateTime value) => DateFormat.Hm(formatLocale).format(value);

  /// Для списка чатов: «14:32», «вчера», «пн», «5 дек.», «05.12.2025».
  String shortDate(DateTime value, {required DateTime now}) {
    final language = formatLocale;
    return switch (_daysBetween(value, now)) {
      <= 0 => time(value),
      1 => this('common.yesterday'),
      < 7 => DateFormat.E(language).format(value),
      _ when value.year == now.year => DateFormat.MMMd(language).format(value),
      _ => DateFormat.yMd(language).format(value),
    };
  }

  /// Заголовок дня в переписке: «Сегодня», «Вчера», «5 декабря».
  String day(DateTime value, {required DateTime now}) {
    return switch (_daysBetween(value, now)) {
      <= 0 => this('common.today'),
      1 => toBeginningOfSentenceCase(this('common.yesterday')),
      _ => date(value, now: now),
    };
  }

  /// «5 декабря», а если год другой, «5 декабря 2025 г.»
  String date(DateTime value, {required DateTime now}) =>
      (value.year == now.year
              ? DateFormat.MMMMd(formatLocale)
              : DateFormat.yMMMMd(formatLocale))
          .format(value);

  /// Ближайший день: «Сегодня», «Завтра», «5 января». Год не нужен,
  /// даже если он уже следующий: запись открыта на два месяца.
  String dayAhead(DateTime value, {required DateTime today}) =>
      switch (_daysBetween(today, value)) {
        0 => this('common.today'),
        1 => this('common.tomorrow'),
        _ => DateFormat.MMMMd(formatLocale).format(value),
      };

  /// «Вторник, 5 января»
  String fullDay(DateTime value) => toBeginningOfSentenceCase(
    DateFormat.MMMMEEEEd(formatLocale).format(value),
  );

  /// Заголовок календаря: «Январь 2027».
  String month(DateTime value) => toBeginningOfSentenceCase(
    DateFormat('LLLL yyyy', formatLocale).format(value),
  );

  /// 1 → «Понедельник»
  String weekday(int number) => toBeginningOfSentenceCase(
    DateFormat.EEEE(formatLocale).format(_weekday(number)),
  );

  /// 1 → «пн»
  String weekdayShort(int number) =>
      DateFormat.E(formatLocale).format(_weekday(number));

  /// Любой день с этим номером: 1 января 2024 это понедельник.
  DateTime _weekday(int number) => DateTime.utc(2024, 1, number);

  /// Календарных дней от [value] до [now]. UTC, чтобы не мешал перевод часов.
  int _daysBetween(DateTime value, DateTime now) => DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(value.year, value.month, value.day)).inDays;
}
