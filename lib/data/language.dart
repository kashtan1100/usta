import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Языки приложения. Название каждого написано на нём самом: так свой язык
/// найдёт и тот, кто не понимает выбранный сейчас.
enum AppLanguage {
  uzbek(
    Locale.fromSubtags(languageCode: 'uz', scriptCode: 'Latn'),
    'Özbekça',
    'Öz',
  ),
  uzbekCyrillic(
    Locale.fromSubtags(languageCode: 'uz', scriptCode: 'Cyrl'),
    'Ўзбекча',
    'Ўз',
  ),
  russian(Locale('ru'), 'Русский', 'Ру'),
  english(Locale('en'), 'English', 'En');

  const AppLanguage(this.locale, this.title, this.mark);

  final Locale locale;
  final String title;

  /// Две буквы для значка.
  final String mark;
}

/// Какой язык выбрал человек. Лежит только на устройстве и к аккаунту
/// не относится: выход его не сбрасывает.
final language = Language();

/// Язык приложения.
class Language extends ChangeNotifier {
  static const _key = 'language';

  AppLanguage _current = AppLanguage.russian;
  AppLanguage get current => _current;

  /// Показать выбор языка перед выбором роли: первый запуск или вернулись
  /// назад, чтобы его сменить.
  bool _asking = false;

  /// Язык ещё не выбирали: сначала спросим.
  bool get asking => _asking;

  /// Вспоминает выбор. Звать один раз до первого экрана. [isNew]: человек
  /// здесь впервые, тогда предлагаем язык устройства и спрашиваем.
  Future<void> restore({required bool isNew}) async {
    final storage = await SharedPreferences.getInstance();
    final saved = AppLanguage.values.asNameMap()[storage.getString(_key)];
    _asking = saved == null && isNew;
    _current = saved ?? (isNew ? _ofDevice() : null) ?? AppLanguage.russian;
    notifyListeners();
  }

  /// Меняет язык сразу и запоминает на устройстве.
  Future<void> choose(AppLanguage value) async {
    if (value != _current) {
      _current = value;
      notifyListeners();
    }
    final storage = await SharedPreferences.getInstance();
    await storage.setString(_key, value.name);
  }

  /// Вернуться к выбору языка.
  void ask() {
    _asking = true;
    notifyListeners();
  }

  /// Язык выбран, дальше.
  Future<void> confirm() async {
    _asking = false;
    notifyListeners();
    await choose(_current);
  }

  static AppLanguage? _ofDevice() {
    for (final locale in WidgetsBinding.instance.platformDispatcher.locales) {
      switch (locale.languageCode) {
        case 'uz':
          return locale.scriptCode == 'Cyrl'
              ? AppLanguage.uzbekCyrillic
              : AppLanguage.uzbek;
        case 'ru':
          return AppLanguage.russian;
        case 'en':
          return AppLanguage.english;
      }
    }
    return null;
  }
}
