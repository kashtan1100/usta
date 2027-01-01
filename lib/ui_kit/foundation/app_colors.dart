import 'package:flutter/material.dart';

/// Все цвета приложения, для светлой и тёмной темы. В экранах не писать
/// `Color(0x...)`, брать `context.colors.ink`: цвет сам подойдёт к теме.
///
/// Имя говорит, где цвет стоит, а не какой он. У цвета фона есть пара
/// с `on`: текст и значки на нём. Новый цвет добавлять в обе палитры,
/// читаемость проверяет `test/theme_test.dart`.
class AppColors {
  const AppColors._({
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.onPrimarySoft,
    required this.brand,
    required this.brandDark,
    required this.brandButton,
    required this.onBrand,
    required this.onBrandSoft,
    required this.accent,
    required this.onAccent,
    required this.ink,
    required this.textSecondary,
    required this.background,
    required this.surface,
    required this.segment,
    required this.inverse,
    required this.onInverse,
    required this.danger,
    required this.dangerFill,
    required this.onDanger,
    required this.busy,
    required this.onBusy,
    required this.favorite,
    required this.star,
    required this.starEmpty,
    required this.track,
    required this.switchOff,
    required this.zone,
    required this.onZone,
  });

  /// Бирюза: главные кнопки, ссылки, выбранное, рамка поля.
  final Color primary;
  final Color onPrimary;

  /// Мягкая бирюза: вторые кнопки, подсветка, открытая строка списка.
  final Color primarySoft;

  /// Текст и значки на [primarySoft], важное на карточке.
  final Color onPrimarySoft;

  /// Большие бирюзовые места: шапка главной, звонок, своё сообщение.
  final Color brand;

  /// Кнопка на экране звонка.
  final Color brandDark;

  /// Кнопка в шапке главной.
  final Color brandButton;
  final Color onBrand;

  /// Второстепенный текст на [brand].
  final Color onBrandSoft;

  /// Мёд: акцент, аватары, «Ждёт ответа», метка «После».
  final Color accent;
  final Color onAccent;

  /// Чернила: основной текст и значки.
  final Color ink;

  /// Подписи и второстепенный текст.
  final Color textSecondary;

  /// Фон экрана.
  final Color background;

  /// Карточки, поля, нижняя панель, диалоги.
  final Color surface;

  /// Выбранная вкладка на [primarySoft].
  final Color segment;

  /// Самое заметное: выбранный чип и день, сообщение внизу экрана.
  final Color inverse;
  final Color onInverse;

  /// Ошибка: текст и рамка поля.
  final Color danger;

  /// Кнопка опасного действия, метка отказа.
  final Color dangerFill;
  final Color onDanger;

  /// Занятый день и занятое окно. Рядом всегда слово или пояснение:
  /// красный различают не все.
  final Color busy;
  final Color onBusy;

  /// Сердечко мастера, который уже в избранном.
  final Color favorite;

  /// Закрашенная звезда.
  final Color star;

  final Color starEmpty;

  /// Пустой шаг и полоска, неактивная кнопка, карта без плиток.
  final Color track;

  /// Выключенный переключатель, день, который нельзя выбрать.
  final Color switchOff;

  /// Красное на карте: куда мастер ездит. Прозрачность задаёт `AppMapZone`.
  final Color zone;

  /// Номер и значок на [zone].
  final Color onZone;

  // Одинаковые в обеих темах.

  static const avatarBlue = Color(0xFF566A8F);
  static const avatarPlum = Color(0xFF8A5E6B);
  static const onAvatar = Color(0xFFFFFFFF);

  /// Метка «До» на фото. Фото от темы не меняется, поэтому и метка тоже.
  static const photoLabel = Color(0xFFFFFFFF);

  /// Текст на [photoLabel] и на медовой метке «После».
  static const onPhotoLabel = Color(0xFF223031);

  /// Из макетов, design/README.md.
  static const light = AppColors._(
    primary: Color(0xFF35706F),
    onPrimary: Color(0xFFFFFFFF),
    primarySoft: Color(0xFFDDE9E5),
    onPrimarySoft: Color(0xFF244F4E),
    brand: Color(0xFF35706F),
    brandDark: Color(0xFF244F4E),
    brandButton: Color(0xFF2A5D5C),
    onBrand: Color(0xFFFFFFFF),
    onBrandSoft: Color(0xFFDDE9E5),
    accent: Color(0xFFF0C883),
    onAccent: Color(0xFF46351A),
    ink: Color(0xFF223031),
    textSecondary: Color(0xFF566769),
    background: Color(0xFFF4F5F1),
    surface: Color(0xFFFFFFFF),
    segment: Color(0xFFFFFFFF),
    inverse: Color(0xFF223031),
    onInverse: Color(0xFFFFFFFF),
    danger: Color(0xFFB5534C),
    dangerFill: Color(0xFFB5534C),
    onDanger: Color(0xFFFFFFFF),
    busy: Color(0xFFF3C9C4),
    onBusy: Color(0xFF8A2C26),
    favorite: Color(0xFFB5534C),
    star: Color(0xFFC98F33),
    starEmpty: Color(0xFFD3DEDA),
    track: Color(0xFFD3DEDA),
    switchOff: Color(0xFF8FA3A3),
    zone: Color(0xFFC6362B),
    onZone: Color(0xFFFFFFFF),
  );

  /// В макетах её нет. Те же бирюза, мёд и чернила: фон из чернил, чем
  /// ближе к человеку, тем светлее, а яркое приглушено, чтобы не слепило.
  static const dark = AppColors._(
    primary: Color(0xFF7DBBB5),
    onPrimary: Color(0xFF0F2B2A),
    primarySoft: Color(0xFF2A4241),
    onPrimarySoft: Color(0xFFB8DBD6),
    brand: Color(0xFF234C4B),
    brandDark: Color(0xFF163433),
    brandButton: Color(0xFF1A3B3A),
    onBrand: Color(0xFFF1F5F3),
    onBrandSoft: Color(0xFFBDD6D2),
    accent: Color(0xFFDDB673),
    onAccent: Color(0xFF3A2A11),
    ink: Color(0xFFE4EAE7),
    textSecondary: Color(0xFFA5B5B4),
    background: Color(0xFF141B1C),
    surface: Color(0xFF1F2A2B),
    segment: Color(0xFF3F5C5B),
    inverse: Color(0xFFBFD0CB),
    onInverse: Color(0xFF1A2526),
    danger: Color(0xFFE69A92),
    dangerFill: Color(0xFFA94D47),
    onDanger: Color(0xFFFFFFFF),
    busy: Color(0xFF6B302C),
    onBusy: Color(0xFFFFD0CA),
    favorite: Color(0xFFE39289),
    star: Color(0xFFE0AC54),
    starEmpty: Color(0xFF637877),
    track: Color(0xFF334343),
    switchOff: Color(0xFF7A8F8E),
    zone: Color(0xFFF0695D),
    onZone: Color(0xFF2B0E0B),
  );
}
