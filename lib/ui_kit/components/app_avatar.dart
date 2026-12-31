import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_theme.dart';

enum AppAvatarTone {
  honey,
  blue,
  plum;

  /// Фон и то, что на нём.
  (Color, Color) of(AppColors colors) => switch (this) {
    honey => (colors.accent, colors.onAccent),
    blue => (AppColors.avatarBlue, AppColors.onAvatar),
    plum => (AppColors.avatarPlum, AppColors.onAvatar),
  };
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
    final (background, foreground) = tone.of(context.colors);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Text(
          _initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 0.35,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ),
    );
  }
}
