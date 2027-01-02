import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_theme.dart';

/// Цвет кружка с буквой.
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

/// Аватар: фото, готовая картинка или инициалы. Размеры из макетов: 44, 52, 68.
///
/// Инициалы видны и пока картинка грузится, и если она не открылась.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.tone = AppAvatarTone.honey,
    this.size = 52,
    this.photo,
    this.picture,
  });

  final String name;
  final AppAvatarTone tone;
  final double size;
  final ImageProvider? photo;

  /// Имя рисунка из `assets/avatars`.
  final String? picture;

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
    final picture = this.picture;
    final photo = this.photo;
    final letters = ColoredBox(
      color: background,
      child: Center(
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
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.3),
          child: picture != null
              ? SvgPicture.asset(
                  'assets/avatars/$picture.svg',
                  fit: BoxFit.cover,
                  placeholderBuilder: (_) => letters,
                  errorBuilder: (_, _, _) => letters,
                )
              : photo == null
              ? letters
              : Image(
                  // Другое фото: не показывать вместо него прежнее.
                  key: ValueKey(photo),
                  image: photo,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  frameBuilder: (_, child, frame, _) =>
                      frame == null ? letters : child,
                  errorBuilder: (_, _, _) => letters,
                ),
        ),
      ),
    );
  }
}
