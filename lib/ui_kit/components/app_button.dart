import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_icon.dart';

enum AppButtonKind {
  /// Главное действие. На экране одна такая кнопка.
  primary(AppColors.primary, AppColors.surface),

  /// Остальные действия.
  secondary(AppColors.primaryLight, AppColors.primaryDark),

  /// Опасное действие: удалить, завершить.
  danger(AppColors.danger, AppColors.surface);

  const AppButtonKind(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// Кнопка высотой 52.
///
/// Неактивная: `onPressed: null`. Ждём ответа: `loading: true`.
/// На всю ширину: положить в `Expanded` или в `Column` со stretch.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.primary,
    this.icon,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final AppIcons? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null || loading;
    final foreground = enabled ? kind.foreground : AppColors.textSecondary;
    final icon = this.icon;

    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: kind.background,
        foregroundColor: kind.foreground,
        disabledBackgroundColor: loading ? kind.background : AppColors.track,
        disabledForegroundColor: foreground,
        minimumSize: const Size(0, AppSizes.control),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        textStyle: AppText.button,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      ),
      child: loading
          ? SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: foreground,
                semanticsLabel: label,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: AppSpacing.sm,
              children: [
                if (icon != null) AppIcon(icon, size: 22, color: foreground),
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    );
  }
}
