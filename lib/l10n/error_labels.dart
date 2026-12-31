import '../data/api.dart';
import 'formats.dart';
import 'translations.dart';

extension ErrorLabels on Translations {
  /// Отказ сервера понятными словами. Незнакомый код это «Что-то пошло не так».
  String error(ApiException error) {
    final wait = error.wait;
    if (wait != null) {
      final key = error.code == 'codeLocked' ? 'codeLocked' : 'tooSoon';
      return this('error.$key', {'time': clock(wait)});
    }
    final left = error.left;
    if (left != null) return this('error.${error.code}', {'count': left});
    if (error case ApiException(
      code: 'travelPrice',
      :final min?,
      :final max?,
    )) {
      return this('travel.range', {'min': sum(min), 'max': sum(max)});
    }
    final key = 'error.${error.code}';
    return this(has(key) ? key : 'error.server');
  }
}
