import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Настоящее фото: с сервера или только что выбранное. Рисунки работ
/// показывает `AppImage`.
///
/// Пока грузится, серая плитка, не открылось: плитка со значком.
class AppPhoto extends StatelessWidget {
  const AppPhoto(
    this.image, {
    super.key,
    required this.label,
    required this.height,
    this.radius = AppRadius.control,
    this.onTap,
  });

  final ImageProvider image;

  /// Читает экранный диктор.
  final String label;
  final double height;
  final double radius;

  /// Обычно открывает фото крупно.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Widget tile([Widget? child]) => ColoredBox(
      color: context.colors.primarySoft,
      child: Center(child: child),
    );
    return Semantics(
      image: true,
      button: onTap != null,
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image(
                image: image,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                frameBuilder: (_, child, frame, isReady) =>
                    isReady || frame != null ? child : tile(),
                errorBuilder: (_, _, _) => tile(
                  AppIcon(
                    AppIcons.picture,
                    color: context.colors.onPrimarySoft,
                  ),
                ),
              ),
              if (onTap != null)
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(onTap: onTap),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
