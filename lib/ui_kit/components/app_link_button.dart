import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Действие словом, без заливки: «Все 126», «Повторить». Высотой 44.
class AppLinkButton extends StatelessWidget {
  const AppLinkButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    // Иначе диктор читает ссылку вместе с текстом рядом.
    container: true,
    button: true,
    child: InkWell(
      onTap: onTap,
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
          child: Text(
            label,
            style: context.text.label.copyWith(color: context.colors.primary),
          ),
        ),
      ),
    ),
  );
}
