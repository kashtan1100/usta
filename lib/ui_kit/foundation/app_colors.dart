import 'package:flutter/material.dart';

/// Все цвета приложения. В экранах не писать `Color(0x...)`, только отсюда.
abstract final class AppColors {
  // Основные, из design/README.md.

  /// Бирюза: главные кнопки, выбранное, шапка главной.
  static const primary = Color(0xFF35706F);

  /// Бирюза тёмная: текст и иконки на [primaryLight].
  static const primaryDark = Color(0xFF244F4E);

  /// Бирюза светлая: вторые кнопки, мягкая подсветка.
  static const primaryLight = Color(0xFFDDE9E5);

  /// Мёд: акцент, аватары, метка «После».
  static const accent = Color(0xFFF0C883);

  /// Чернила: основной текст, выбранный чип.
  static const ink = Color(0xFF223031);

  /// Серый: подписи и второстепенный текст.
  static const textSecondary = Color(0xFF566769);

  /// Фон экрана.
  static const background = Color(0xFFF4F5F1);

  /// Белый: карточки, поля, нижняя панель, текст на бирюзе.
  static const surface = Color(0xFFFFFFFF);

  // Дополнительные, встречаются в макетах экранов.

  /// Текст на [accent].
  static const onAccent = Color(0xFF46351A);

  /// Опасное действие и ошибка.
  static const danger = Color(0xFFB5534C);

  /// Пустой шаг, пустая звезда, неактивная кнопка.
  static const track = Color(0xFFD3DEDA);

  /// Выключенный переключатель.
  static const switchOff = Color(0xFF8FA3A3);

  /// Кнопка на бирюзовой шапке.
  static const headerButton = Color(0xFF2A5D5C);

  /// Сердечко мастера, который уже в избранном.
  static const favorite = Color(0xFFB5534C);

  static const avatarBlue = Color(0xFF566A8F);
  static const avatarPlum = Color(0xFF8A5E6B);
}
