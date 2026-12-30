import '../data/api.dart';
import 'formats.dart';
import 'translations.dart';

extension ErrorLabels on Translations {
  /// Отказ сервера понятными словами. Незнакомый код это «Что-то пошло не так».
  String error(ApiException error) {
    final wait = error.wait;
    if (wait != null) return this('error.tooSoon', {'time': clock(wait)});
    final key = 'error.${error.code}';
    return this(has(key) ? key : 'error.server');
  }
}
