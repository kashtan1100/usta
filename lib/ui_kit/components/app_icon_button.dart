import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Вид кнопки с иконкой.
enum AppIconButtonKind {
  /// Цвет карточки: шапка экрана, поверх фото.
  surface,

  /// Светлая бирюза: позвонить из чата.
  secondary,

  /// Бирюза: отправить сообщение.
  primary,

  /// Цвет фона: на белой панели.
  muted;

  /// Фон и то, что на нём.
  (Color, Color) of(AppColors colors) => switch (this) {
    surface => (colors.surface, colors.ink),
    secondary => (colors.primarySoft, colors.onPrimarySoft),
    primary => (colors.primary, colors.onPrimary),
    muted => (colors.background, colors.ink),
  };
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
    final (background, foreground) = kind.of(context.colors);
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: background,
        disabledBackgroundColor: context.colors.track,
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
            ? context.colors.textSecondary
            : color ?? foreground,
      ),
    );
  }
}

/// Кнопка «Назад»: закрывает текущий экран.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  /// По умолчанию закрывает экран.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: AppIcons.back,
      label: context.t('common.back'),
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
    );
  }
}
