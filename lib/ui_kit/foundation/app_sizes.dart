/// Отступы. Выбирать ближайший, своих чисел не добавлять.
abstract final class AppSpacing {
  /// 4: иконка и число рядом.
  static const xxs = 4.0;

  /// 6: подпись и поле, картинки в ряду.
  static const xs = 6.0;

  /// 8: чипы, иконка и текст.
  static const sm = 8.0;

  /// 10: кнопки рядом, карточки в сетке.
  static const md = 10.0;

  /// 12: заголовок раздела и содержимое, части карточки.
  static const lg = 12.0;

  /// 14: внутри карточки.
  static const card = 14.0;

  /// 16: поля экрана слева и справа.
  static const page = 16.0;

  /// 20: ряды в сетке работ.
  static const xl = 20.0;

  /// 24: сверху и снизу страницы без заголовка, у меню на компьютере.
  static const xxl = 24.0;

  /// 28: между разделами экрана.
  static const section = 28.0;
}

/// Скругления.
abstract final class AppRadius {
  /// 8: маленькие картинки.
  static const small = 8.0;

  /// 10: картинки в карточке, метки.
  static const image = 10.0;

  /// 14: кнопки, поля, фото.
  static const control = 14.0;

  /// 18: карточки.
  static const card = 18.0;
}

/// Высоты. Меньше 44 нажимаемые элементы не делать.
abstract final class AppSizes {
  /// Кнопка и поле.
  static const control = 52.0;

  /// Поле сообщения и кнопки в чате.
  static const message = 48.0;

  /// Чип и кнопка с иконкой.
  static const touch = 44.0;
}
