import '../data/api.dart';
import 'booking_labels.dart';
import 'formats.dart';
import 'translations.dart';

/// Ошибки словами.
extension ErrorLabels on Translations {
  /// Отказ сервера понятными словами. Незнакомый код это «Что-то пошло не так».
  String error(ApiException error) {
    final wait = error.wait;
    if (wait != null) {
      final key = switch (error.code) {
        'codeLocked' || 'tooManyPhotos' => error.code,
        _ => 'tooSoon',
      };
      return this('error.$key', {'time': clock(wait)});
    }
    final left = error.left;
    if (error.code == 'optionTaken' && (left ?? 0) == 0) {
      return this('error.optionsTaken');
    }
    // В этих отказах суммы и сроки, а не «осталось N попыток».
    final values = switch (error) {
      ApiException(code: 'refundChanged', :final left?) => {'left': sum(left)},
      ApiException(code: 'refundLimit', :final max?) => {'max': sum(max)},
      ApiException(code: 'blockLimit', :final max?) => {'max': max},
      ApiException(code: 'refundTooMuch', :final labor?, :final materials?) => {
        'labor': sum(labor),
        'materials': sum(materials),
      },
      ApiException(code: 'ticketTaken', :final name?) => {'name': name},
      _ => null,
    };
    if (values != null) return this('error.${error.code}', values);
    if (left != null) return this('error.${error.code}', {'count': left});
    if (error case ApiException(code: 'masterPaused', :final until?)) {
      return this('error.masterPausedUntil', {'time': deadline(until)});
    }
    if (error case ApiException(
      code: 'travelPrice' || 'workPrice' || 'hourPrice',
      :final min?,
      :final max?,
    )) {
      return this('travel.range', {'min': sum(min), 'max': sum(max)});
    }
    final key = 'error.${error.code}';
    return this(has(key) ? key : 'error.server');
  }
}
