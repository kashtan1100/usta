import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Действие словом, без заливки: «Все 126», «Повторить». Высотой 44.
class AppLinkButton extends StatelessWidget {
  const AppLinkButton({
    super.key,
    required this.label,
    required this.onTap,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onTap;

  /// Ждём ответа: нажать ещё раз нельзя.
  final bool loading;

  @override
  Widget build(BuildContext context) => Semantics(
    // Иначе диктор читает ссылку вместе с текстом рядом.
    container: true,
    button: true,
    child: InkWell(
      onTap: loading ? null : onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSizes.touch,
          minWidth: AppSizes.touch,
        ),
        // Место не занимает целиком: рядом может стоять ещё одна.
        child: Align(
          alignment: Alignment.centerRight,
          widthFactor: 1,
          heightFactor: 1,
          child: loading
              ? SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: context.colors.primary,
                    semanticsLabel: label,
                  ),
                )
              : Text(
                  label,
                  style: context.text.label.copyWith(
                    color: context.colors.primary,
                  ),
                ),
        ),
      ),
    ),
  );
}
