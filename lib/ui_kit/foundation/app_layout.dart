import 'package:flutter/widgets.dart';

/// Размер окна. Зависит от ширины, а не от системы: узкое окно
/// на компьютере выглядит как телефон.
enum AppLayout {
  /// До 600: телефон.
  phone,

  /// От 600 до 1000: планшет, телефон на боку.
  tablet,

  /// От 1000: компьютер.
  desktop;

  static AppLayout of(BuildContext context) =>
      switch (MediaQuery.sizeOf(context).width) {
        < 600 => phone,
        < 1000 => tablet,
        _ => desktop,
      };

  bool get isPhone => this == phone;
  bool get isDesktop => this == desktop;
}

/// Наибольшая ширина содержимого, чтобы на большом экране не растягивалось.
abstract final class AppWidth {
  /// Каталог, страница мастера.
  static const page = 1120.0;

  /// Анкета, фильтры, вход.
  static const form = 640.0;

  /// Экран звонка: три кнопки рядом не должны разъезжаться.
  static const call = 400.0;
}
