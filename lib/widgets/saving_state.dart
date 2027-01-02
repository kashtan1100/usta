import 'package:flutter/material.dart';

import '../data/api.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Экран, который отправляет форму: пока ждём, [saving], отказ сервера
/// показываем сообщением, а заполненное остаётся на месте.
///
/// Формы о записи в панели снизу делать через `BookingFormState`, действия
/// сотрудника через `ReasonForm`.
mixin SavingState<T extends StatefulWidget> on State<T> {
  /// Показать на кнопке: `loading: saving`.
  bool saving = false;

  /// Отправляет. true: получилось и экран ещё открыт, можно сказать об этом
  /// или уйти с него. Второе нажатие, пока ждём, ничего не отправит.
  Future<bool> save(Future<void> Function() send) async {
    if (saving) return false;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => saving = true);
    ApiException? failure;
    try {
      await send();
    } on ApiException catch (error) {
      failure = error;
    }
    if (!mounted) return false;
    setState(() => saving = false);
    if (failure == null) return true;
    showAppMessage(context, context.t.error(failure));
    return false;
  }
}
