import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
  more,
  offline,
  calendar,
  calendarFilled,
  // Связь
  phone,
  chat,
  chatFilled,
  send,
  microphone,
  microphoneOff,
  speaker,
  // Вход
  telegram,
  google,
  // Меню и роли
  home,
  homeOutline,
  profile,
  repair,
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
}

/// Иконка кита. Без [color] остаётся в цвете макета.
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size = 24, this.color});

  final AppIcons icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color;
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
