import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:usta/l10n/formats.dart';
import 'package:usta/l10n/translations.dart';

void main() {
  final t = Translations(
    const Locale('ru'),
    jsonDecode(File('design/locales/ru.json').readAsStringSync())
        as Map<String, dynamic>,
  );

  /// Неразрывные пробелы из форматов чисел заменяем на обычные.
  String plain(String text) => text.replaceAll(RegExp('[\u00A0\u202F]'), ' ');

  test('формы множественного числа', () {
    const expected = {
      1: '1 работа',
      2: '2 работы',
      5: '5 работ',
      11: '11 работ',
      21: '21 работа',
      22: '22 работы',
      48: '48 работ',
      112: '112 работ',
    };
    expected.forEach((count, text) {
      expect(t('common.works', {'count': count}), text);
    });
    expect(t.word('common.works', 48), 'работ');
    expect(t.word('common.works', 31), 'работа');
  });

  test('время в чатах', () async {
    await initializeDateFormatting('ru');
    // Среда.
    final now = DateTime(2026, 3, 4, 0, 30);
    String short(DateTime date) => plain(t.shortDate(date, now: now));
    String day(DateTime date) => plain(t.day(date, now: now));

    expect(short(DateTime(2026, 3, 4, 0, 5)), '00:05');
    expect(short(DateTime(2026, 3, 3, 23, 59)), 'вчера');
    expect(short(DateTime(2026, 3, 2)), 'пн');
    expect(short(DateTime(2026, 2, 25)), '25 февр.');
    expect(short(DateTime(2025, 12, 5)), '05.12.2025');
    expect(day(now), 'Сегодня');
    expect(day(DateTime(2026, 3, 3)), 'Вчера');
    expect(day(DateTime(2026, 3, 2)), '2 марта');
    expect(day(DateTime(2025, 12, 5)), '5 декабря 2025 г.');

    expect(plain(t.date(DateTime(2026, 3, 5), now: now)), '5 марта');
    expect(plain(t.date(DateTime(2027), now: now)), '1 января 2027 г.');

    expect(t.callDuration(const Duration(minutes: 3, seconds: 9)), '3 минуты');
    expect(t.callDuration(const Duration(seconds: 42)), '42 секунды');
    expect(t.clock(const Duration(seconds: 42), padded: true), '00:42');
  });

  test('цены, рейтинг и сроки', () {
    expect(
      plain(t('common.priceFrom', {'price': t.amount(150000)})),
      'от 150 000 сум',
    );
    expect(plain(t.amount(4200000)), '4,2 млн');
    expect(plain(t.amount(18000000)), '18 млн');
    expect(plain(t.number(4200000)), '4 200 000');
    expect(plain(t.shortAmount(500000)), '500 тыс.');
    expect(plain(t.shortAmount(1500000)), '1,5 млн');
    expect(plain(t.shortAmount(123456)), '123 456');
    expect(t.rating(4.9), '4,9');
    expect(t.term(const Duration(hours: 3)), '3 часа');
    expect(t.term(const Duration(days: 9)), '9 дней');
  });
}
