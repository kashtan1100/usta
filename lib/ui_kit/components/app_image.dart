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
