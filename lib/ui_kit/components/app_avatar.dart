import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';

enum AppAvatarTone {
  honey(AppColors.accent, AppColors.onAccent),
  blue(AppColors.avatarBlue, AppColors.surface),
  plum(AppColors.avatarPlum, AppColors.surface);

  const AppAvatarTone(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// Аватар с инициалами. Размеры из макетов: 44, 52, 68.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.tone = AppAvatarTone.honey,
    this.size = 52,
  });

  final String name;
  final AppAvatarTone tone;
  final double size;

  /// «Шерзод Каримов» → «ШК», «Алишер» → «А».
  String get _initials => name
      .split(' ')
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Text(
          _initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 0.35,
            fontWeight: FontWeight.w700,
            color: tone.foreground,
          ),
        ),
      ),
    );
  }
}
