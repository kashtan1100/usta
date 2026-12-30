import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/message_format.dart';

/// Тексты интерфейса из `design/locales/<язык>.json`.
///
/// Новый язык: положить рядом файл, например `uz.json`, и добавить его
/// в [supportedLocales].
class Translations {
  Translations(this.locale, Map<String, dynamic> json) {
    _flatten(json, '');
  }

  static const supportedLocales = [Locale('ru')];
  static const LocalizationsDelegate<Translations> delegate = _Delegate();

  static Translations of(BuildContext context) =>
      Localizations.of<Translations>(context, Translations)!;

  final Locale locale;
  final Map<String, String> _messages = {};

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

extension TranslationsContext on BuildContext {
  Translations get t => Translations.of(this);
}

class _Delegate extends LocalizationsDelegate<Translations> {
  const _Delegate();

  @override
  bool isSupported(Locale locale) => Translations.supportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<Translations> load(Locale locale) async {
    final source = await rootBundle.loadString(
      'design/locales/${locale.languageCode}.json',
    );
    return Translations(locale, jsonDecode(source) as Map<String, dynamic>);
  }

  @override
  bool shouldReload(_Delegate old) => false;
}
