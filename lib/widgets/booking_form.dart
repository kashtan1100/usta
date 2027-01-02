import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/bookings.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Отправка формы о записи: ожидание, ошибка под полем, закрытие.
///
/// Открывать через [showAppFormSheet].
///
/// Форма проверяет поля сама и зовёт [submit]. Показать она должна
/// [sending] на кнопке и [error] под главным полем.
mixin BookingFormState<T extends StatefulWidget> on State<T> {
  bool sending = false;
  String? error;

  /// Зовёт [change]. Он возвращает текст, с которым закрыть форму, или null,
  /// если она остаётся открытой: тогда причину он кладёт в [error].
  ///
  /// Нет связи или ошибка из [fixable]: форма остаётся, можно исправить
  /// и повторить. Любая другая значит, что запись уже изменилась: обновляем
  /// её и закрываемся.
  Future<void> submit(
    Future<String?> Function() change, {
    Set<String> fixable = const {},
  }) async {
    if (sending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final t = context.t;
    final navigator = Navigator.of(context);
    setState(() {
      sending = true;
      error = null;
    });
    String? message;
    try {
      message = await change();
    } on ApiException catch (failure) {
      final canRetry =
          failure.code == ApiException.offline ||
          failure.code == ApiException.server ||
          fixable.contains(failure.code);
      if (canRetry) {
        error = t.error(failure);
      } else {
        await bookings.load();
        message = t.error(failure);
      }
    }
    if (!mounted) return;
    if (message != null) {
      navigator.pop(message);
    } else {
      setState(() => sending = false);
    }
  }
}
