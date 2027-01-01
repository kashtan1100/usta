import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Кнопка на экране звонка: иконка в большом квадрате и подпись под ним.
/// Ставить на `Material` фирменного цвета `brand`.
class AppCallButton extends StatelessWidget {
  const AppCallButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.on,
    this.highlighted = false,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback onTap;

  /// Включено или нет, для экранного диктора. null, если это не переключатель.
  final bool? on;

  /// Белая: не так, как в начале звонка.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: on,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Column(
          spacing: AppSpacing.sm,
          children: [
            Ink(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: highlighted
                    ? context.colors.onBrand
                    : context.colors.brandDark,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Center(
                child: AppIcon(
                  icon,
                  size: 28,
                  color: highlighted
                      ? context.colors.brandDark
                      : context.colors.onBrand,
                ),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: context.text.caption.copyWith(
                color: context.colors.onBrand,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
