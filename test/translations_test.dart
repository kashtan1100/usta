import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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
