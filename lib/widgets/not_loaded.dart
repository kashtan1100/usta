import 'package:flutter/material.dart';

import '../data/api.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Показать пока нечего: ждём ответа сервера, а если он не пришёл, говорим
/// почему и предлагаем повторить. Одно на все экраны.
class NotLoaded extends StatelessWidget {
  const NotLoaded({super.key, required this.error, required this.onRetry});

  /// null: ещё ждём.
  final ApiException? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final error = this.error;
    if (error == null) return AppLoading(label: t('common.loading'));
    return AppEmpty(
      icon: AppIcons.offline,
      title: t.error(error),
      hint: t('error.retryHint'),
      action: AppButton(label: t('common.retry'), onPressed: onRetry),
    );
  }
}
