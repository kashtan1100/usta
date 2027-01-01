import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/message_format.dart';

import '../data/language.dart';
import 'uzbek_dates.dart';

/// Тексты интерфейса из `design/locales/<язык>.json`.
///
/// Новый язык: положить рядом файл и добавить его в [AppLanguage].
/// `uz_Cyrl.json` руками не менять, его собирает `tool/uz_cyrillic.dart`.
class Translations {
  Translations(this.locale, Map<String, dynamic> json) {
    _flatten(json, '');
  }

  static final supportedLocales = [
    for (final language in AppLanguage.values) language.locale,
  ];
  static const LocalizationsDelegate<Translations> delegate = _Delegate();

  static Translations of(BuildContext context) =>
      Localizations.of<Translations>(context, Translations)!;

  final Locale locale;

  /// Имя языка для чисел и дат: у узбекского важно, какие буквы.
  String get formatLocale => '$locale';
  final Map<String, String> _messages = {};

  /// Вложенные группы файла превращает в ключи через точку.
  void _flatten(Map<String, dynamic> json, String prefix) {
    json.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        _flatten(value, '$prefix$key.');
      } else {
        _messages['$prefix$key'] = value as String;
      }
    });
  }

  /// Текст по ключу. Переменные и формы числа (ICU plural) берутся из [args].
  String call(String key, [Map<String, Object> args = const {}]) =>
      _format(_pattern(key), args);

  /// Только слово в нужной форме, без числа: «работ» для 48.
  /// Нужно там, где число в макете стоит отдельной строкой.
  String word(String key, int count) =>
      _format(_pattern(key).replaceAll('#', ''), {'count': count}).trim();

  /// Есть ли такой ключ.
  bool has(String key) => _messages.containsKey(key);

  String _pattern(String key) {
    final pattern = _messages[key];
    assert(pattern != null, 'Нет перевода для ключа "$key"');
    return pattern ?? key;
  }

  String _format(String pattern, Map<String, Object> args) => args.isEmpty
      ? pattern
      : MessageFormat(pattern, locale: locale.languageCode).format(args);
}

/// Тексты в экранах: `context.t('master.call')`.
extension TranslationsContext on BuildContext {
  Translations get t => Translations.of(this);
}

/// Загружает тексты языка, когда его выбрали.
class _Delegate extends LocalizationsDelegate<Translations> {
  const _Delegate();

  @override
  bool isSupported(Locale locale) => Translations.supportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<Translations> load(Locale locale) async {
    if (locale.languageCode == 'uz') addUzbekDates();
    // Не `loadString`: файл больше 50 КБ он разбирает в отдельном потоке,
    // и тесты с остановленным временем его не дождутся.
    final file = await rootBundle.load(
      'design/locales/${locale.scriptCode == 'Cyrl' ? 'uz_Cyrl' : locale.languageCode}.json',
    );
    final source = utf8.decode(Uint8List.sublistView(file));
    return Translations(locale, jsonDecode(source) as Map<String, dynamic>);
  }

  @override
  bool shouldReload(_Delegate old) => false;
}
