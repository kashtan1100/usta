import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_theme.dart';

/// Все иконки. Новая: положить `имя.svg` в assets/icons и добавить имя сюда.
enum AppIcons {
  // Общие
  back,
  next,
  close,
  check,
  plus,
  minus,
  edit,
  search,
  filters,
  heart,
  heartFilled,
  share,
  star,
  pin,
  pinFilled,
  locate,
  route,
  move,
  resize,
  more,
  offline,
  calendar,
  calendarFilled,
  wallet,
  camera,
  picture,
  warning,
  // Связь
  phone,
  chat,
  chatFilled,
  send,
  microphone,
  microphoneOff,
  speaker,
  support,
  // Вход
  telegram,
  google,
  // Меню и роли
  home,
  homeOutline,
  profile,
  repair,
  shield,
  journal,
  // Профессии
  plumber,
  electrician,
  finishing,
  tiling,
  furniture,
  climate,
  welding,
  // Знак Usta
  logo;

  String get asset => 'assets/icons/$name.svg';

  /// Цвет, если другого не просили: как в макете, только из палитры.
  /// null: рисунок в несколько цветов, не перекрашивать.
  Color? _color(AppColors colors) => switch (this) {
    logo => null,
    star => colors.star,
    pin => colors.accent,
    back || share || filters => colors.ink,
    phone || close => colors.onPrimarySoft,
    search ||
    plumber ||
    electrician ||
    finishing ||
    tiling ||
    furniture ||
    climate ||
    welding ||
    home ||
    calendarFilled ||
    chatFilled ||
    more => colors.primary,
    _ => colors.textSecondary,
  };
}

/// Иконка кита. Без [color] своя, как в макете, и подходит к теме.
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size = 24, this.color});

  final AppIcons icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? icon._color(context.colors);
    return SvgPicture.asset(
      icon.asset,
      width: size,
      height: size,
      excludeFromSemantics: true,
      colorFilter: color == null
          ? null
          : ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
