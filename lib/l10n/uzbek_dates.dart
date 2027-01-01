import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/date_symbols.dart';

/// Названия месяцев и дней на новой латинице и на кириллице: в библиотеке
/// intl узбекский только на прежней латинице.
void addUzbekDates() {
  _add(
    'uz_Latn',
    months:
        'yanvar fevral mart aprel may iyun iyul avgust sentabr oktabr '
        'noyabr dekabr',
    shortMonths: 'yan fev mar apr may iyn iyl avg sen okt noy dek',
    weekdays: 'yakşanba duşanba seşanba çorşanba payşanba juma şanba',
    shortWeekdays: 'yak du se ço pa ju şa',
    year: 'yil',
  );
  _add(
    'uz_Cyrl',
    months:
        'январь февраль март апрель май июнь июль август сентябрь октябрь '
        'ноябрь декабрь',
    shortMonths: 'янв фев мар апр май июн июл авг сен окт ноя дек',
    weekdays: 'якшанба душанба сешанба чоршанба пайшанба жума шанба',
    shortWeekdays: 'як ду се чо па жу ша',
    year: 'йил',
  );
}

/// Добавляет названия дней и месяцев для одного языка.
void _add(
  String locale, {
  required String months,
  required String shortMonths,
  required String weekdays,
  required String shortWeekdays,
  required String year,
}) {
  final monthNames = months.split(' ');
  final shortMonthNames = shortMonths.split(' ');
  final weekdayNames = weekdays.split(' ');
  final shortWeekdayNames = shortWeekdays.split(' ');
  String first(String name) => name[0].toUpperCase();
  final narrowMonths = [...monthNames.map(first)];
  final narrowWeekdays = [...weekdayNames.map(first)];
  const quarters = ['1', '2', '3', '4'];
  initializeDateFormattingCustom(
    locale: locale,
    symbols: DateSymbols(
      NAME: locale,
      ERAS: const ['', ''],
      ERANAMES: const ['', ''],
      NARROWMONTHS: narrowMonths,
      STANDALONENARROWMONTHS: narrowMonths,
      MONTHS: monthNames,
      STANDALONEMONTHS: monthNames,
      SHORTMONTHS: shortMonthNames,
      STANDALONESHORTMONTHS: shortMonthNames,
      WEEKDAYS: weekdayNames,
      STANDALONEWEEKDAYS: weekdayNames,
      SHORTWEEKDAYS: shortWeekdayNames,
      STANDALONESHORTWEEKDAYS: shortWeekdayNames,
      NARROWWEEKDAYS: narrowWeekdays,
      STANDALONENARROWWEEKDAYS: narrowWeekdays,
      SHORTQUARTERS: quarters,
      QUARTERS: quarters,
      AMPMS: const ['AM', 'PM'],
      DATEFORMATS: const ['EEEE, d-MMMM, y', 'd-MMMM, y', 'd-MMM, y', 'yMd'],
      TIMEFORMATS: const ['HH:mm:ss', 'HH:mm:ss', 'HH:mm:ss', 'HH:mm'],
      DATETIMEFORMATS: const ['{1}, {0}', '{1}, {0}', '{1}, {0}', '{1}, {0}'],
      FIRSTDAYOFWEEK: 0,
      WEEKENDRANGE: const [5, 6],
      FIRSTWEEKCUTOFFDAY: 6,
    ),
    // Только то, что нужно в `formats.dart`.
    patterns: {
      'E': 'ccc',
      'EEEE': 'cccc',
      'Hm': 'HH:mm',
      'MMMd': 'd-MMM',
      'MMMMd': 'd-MMMM',
      'MMMMEEEEd': 'EEEE, d-MMMM',
      'yMd': 'dd.MM.yyyy',
      'yMMMMd': "y-'$year' d-MMMM",
    },
  );
}
