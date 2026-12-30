import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../foundation/app_sizes.dart';

/// Картинка работы на всю ширину места, лишнее обрезается.
///
/// Сейчас берёт рисунок `assets/images/<name>.svg`. Когда появятся фото
/// с сервера, поменять нужно будет только этот файл.
class AppImage extends StatelessWidget {
  const AppImage(
    this.name, {
    super.key,
    required this.height,
    this.radius = AppRadius.control,
  });

  final String name;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      // С обычной обрезкой на Android под картинкой видна тонкая линия.
      clipBehavior: Clip.antiAliasWithSaveLayer,
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: SvgPicture.asset(
          'assets/images/$name.svg',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// Картинка, на которую нажимают. [label] читает экранный диктор.
class AppImageButton extends StatelessWidget {
  const AppImageButton(
    this.name, {
    super.key,
    required this.label,
    required this.height,
    required this.onTap,
  });

  final String name;
  final String label;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Stack(
        children: [
          AppImage(name, height: height),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
