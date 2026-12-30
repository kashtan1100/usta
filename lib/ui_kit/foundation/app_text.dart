import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Стили текста. Название говорит, где стиль применять.
///
/// Другой цвет: `AppText.caption.copyWith(color: AppColors.ink)`.
abstract final class AppText {
  /// 28/34, 800. Крупный заголовок: «Кто вы?».
  static const display = TextStyle(
    fontFamily: 'Onest',
    fontSize: 28,
    height: 34 / 28,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 22/28, 700. Заголовок экрана.
  static const title = TextStyle(
    fontFamily: 'Onest',
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 20/26, 700. Заголовок раздела.
  static const section = TextStyle(
    fontFamily: 'Onest',
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 18/24, 700. Число в показателях, выбор роли.
  static const stat = TextStyle(
    fontFamily: 'Onest',
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 17/22, 600. Имя мастера.
  static const name = TextStyle(
    fontFamily: 'Onest',
    fontSize: 17,
    height: 22 / 17,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 16/22, 600. Кнопка. Цвет задаёт сама кнопка.
  static const button = TextStyle(
    fontFamily: 'Onest',
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );

  /// 16/22, 400. Текст в поле ввода, строка настройки.
  static const input = TextStyle(
    fontFamily: 'Onest',
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 15/22, 400. Обычный текст, отзыв, описание.
  static const body = TextStyle(
    fontFamily: 'Onest',
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 15/20, 600. Название работы, коллекции, оценка.
  static const label = TextStyle(
    fontFamily: 'Onest',
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 14/20, 400, серый. Подпись.
  static const caption = TextStyle(
    fontFamily: 'Onest',
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: AppColors.textSecondary,
  );

  /// 14/20, 600. Чип, цена.
  static const captionStrong = TextStyle(
    fontFamily: 'Onest',
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: AppColors.ink,
  );

  /// 13/18, 400, серый. Мелкая подпись, время.
  static const small = TextStyle(
    fontFamily: 'Onest',
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: AppColors.textSecondary,
  );

  /// 12/16, 500. Нижнее меню, плитки профессий.
  static const tiny = TextStyle(
    fontFamily: 'Onest',
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    color: AppColors.ink,
  );
}
