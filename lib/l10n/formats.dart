import 'package:intl/intl.dart';

import 'translations.dart';

/// Числа, цены и сроки в том виде, как они показаны в макетах.
extension Formats on Translations {
  /// 4.9 → «4,9»
  String rating(double value) =>
      NumberFormat('0.0', locale.languageCode).format(value);

  /// 350000 → «350 000», 4200000 → «4,2 млн»
  String amount(int value) {
    final format = value >= 1000000
        ? NumberFormat.compact(locale: locale.languageCode)
        : NumberFormat.decimalPattern(locale.languageCode);
    return format.format(value);
  }

  /// Меньше суток показываем в часах, иначе в днях.
  String term(Duration value) => value.inDays > 0
      ? this('common.days', {'count': value.inDays})
      : this('common.hours', {'count': value.inHours});
}
