import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';

/// Плитка «добавить фото». Высоту задавать как у фото рядом.
class AppPhotoButton extends StatelessWidget {
  const AppPhotoButton({
    super.key,
    required this.label,
    required this.onTap,
    this.height = 108,
    this.accent = false,
  });

  final String label;
  final VoidCallback onTap;
  final double height;

  /// Медовая: главная плитка в сетке работ.
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final foreground = accent
        ? context.colors.onAccent
        : context.colors.onPrimarySoft;
    return Semantics(
      button: true,
      child: Material(
        color: accent ? context.colors.accent : context.colors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: AppSpacing.xs,
                children: [
                  AppIcon(AppIcons.plus, size: 26, color: foreground),
                  Flexible(
                    // На узкой плитке с крупным шрифтом слово не рвётся.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: context.text.captionStrong.copyWith(
                          color: foreground,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
