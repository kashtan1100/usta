import 'package:flutter/material.dart';

import '../foundation/app_theme.dart';

/// Ждём ответа, показать пока нечего. На кнопке: `AppButton(loading: true)`.
class AppLoading extends StatelessWidget {
  const AppLoading({super.key, required this.label});

  /// Читает экранный диктор: «Загружаем».
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Center(
      child: SizedBox.square(
        dimension: 36,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: context.colors.primary,
          semanticsLabel: label,
        ),
      ),
    ),
  );
}
