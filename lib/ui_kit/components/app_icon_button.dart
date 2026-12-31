import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import 'app_icon.dart';

enum AppIconButtonKind {
  /// Белая: шапка экрана, поверх фото.
  surface(AppColors.surface, AppColors.ink),

  /// Светлая бирюза: позвонить из чата.
  secondary(AppColors.primaryLight, AppColors.primaryDark),

  /// Бирюза: отправить сообщение.
  primary(AppColors.primary, AppColors.surface),

  /// Цвет фона: на белой панели.
  muted(AppColors.background, AppColors.ink);

  const AppIconButtonKind(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// Квадратная кнопка с иконкой, 44. [label] читает экранный диктор.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.kind = AppIconButtonKind.surface,
    this.size = AppSizes.touch,
    this.color,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback? onPressed;
  final AppIconButtonKind kind;
  final double size;

  /// Цвет иконки, если он что-то значит: закрашенное сердечко.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: kind.background,
        disabledBackgroundColor: AppColors.track,
        fixedSize: Size.square(size),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: AppIcon(
        icon,
        color: onPressed == null
            ? AppColors.textSecondary
            : color ?? kind.foreground,
      ),
    );
  }
}

/// Кнопка «Назад»: закрывает текущий экран.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: AppIcons.back,
      label: context.t('common.back'),
      onPressed: () => Navigator.of(context).maybePop(),
    );
  }
}
