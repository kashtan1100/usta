import 'package:intl/intl.dart';

import 'translations.dart';

/// Сколько цифр в номере после +998.
const phoneLength = 9;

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

  /// 1500000 → «1 500 000», всегда целиком. Для полей ввода.
  String number(int value) =>
      NumberFormat.decimalPattern(locale.languageCode).format(value);

  /// 500000 → «500 тыс.», 1500000 → «1,5 млн». Для чипов.
  /// Если коротко точно не записать, остаётся целиком: «123 456».
  String shortAmount(int value) => RegExp(r'^\d{1,3}0*$').hasMatch('$value')
      ? NumberFormat.compact(locale: locale.languageCode).format(value)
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

  /// 42 секунды → «0:42»
  String clock(Duration value) =>
      '${value.inMinutes}:'
      '${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  /// Меньше суток показываем в часах, иначе в днях.
  String term(Duration value) => value.inDays > 0
      ? this('common.days', {'count': value.inDays})
      : this('common.hours', {'count': value.inHours});
}
