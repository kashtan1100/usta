import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Стили текста. Название говорит, где стиль применять.
///
/// Брать из темы: `context.text.caption`. Другой цвет:
/// `context.text.caption.copyWith(color: context.colors.ink)`.
class AppText {
  AppText(this._colors);

  final AppColors _colors;

  /// Шрифт всего приложения. Файл подключён в pubspec.yaml.
  static const family = 'Inter';

  /// 28/34, 800. Крупный заголовок: «Кто вы?».
  late final display = TextStyle(
    fontFamily: family,
    fontSize: 28,
    height: 34 / 28,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 44/52, 800, с промежутками. Код, который читают вслух с экрана.
  late final code = TextStyle(
    fontFamily: family,
    fontSize: 44,
    height: 52 / 44,
    fontWeight: FontWeight.w800,
    letterSpacing: 10,
    color: _colors.onPrimarySoft,
  );

  /// 22/28, 700. Заголовок экрана.
  late final title = TextStyle(
    fontFamily: family,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 20/26, 700. Заголовок раздела.
  late final section = TextStyle(
    fontFamily: family,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 18/24, 700. Число в показателях, выбор роли.
  late final stat = TextStyle(
    fontFamily: family,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 17/22, 600. Имя мастера.
  late final name = TextStyle(
    fontFamily: family,
    fontSize: 17,
    height: 22 / 17,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 16/22, 600. Кнопка. Цвет задаёт сама кнопка.
  static const button = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );

  /// 16/22, 400. Текст в поле ввода, строка настройки.
  late final input = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 16/24, 400, серый. Пояснение под заголовком экрана.
  late final lead = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: _colors.textSecondary,
  );

  /// 15/22, 400. Обычный текст, отзыв, описание.
  late final body = TextStyle(
    fontFamily: family,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 15/20, 600. Название работы, коллекции, оценка.
  late final label = TextStyle(
    fontFamily: family,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 14/20, 400, серый. Подпись.
  late final caption = TextStyle(
    fontFamily: family,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: _colors.textSecondary,
  );

  /// 14/20, 600. Чип, цена.
  late final captionStrong = TextStyle(
    fontFamily: family,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: _colors.ink,
  );

  /// 13/18, 400, серый. Мелкая подпись, время.
  late final small = TextStyle(
    fontFamily: family,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: _colors.textSecondary,
  );

  /// 13/16, 500. Нижнее меню, плитки профессий. Мельче 13 кириллицу не делать.
  late final tiny = TextStyle(
    fontFamily: family,
    fontSize: 13,
    height: 16 / 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    color: _colors.ink,
  );
}
