/// Что бот и страница Google пишут человеку, на четырёх языках приложения.
/// Приложение присылает свой язык в `/auth/start`.
enum LoginTexts {
  ru(
    page: 'ru',
    codeTitle: 'Код для входа в Usta',
    enter: 'Вернитесь в приложение и введите код, он действует 5 минут.',
    secret:
        'Никому не сообщайте код. Если вы не входили в Usta, '
        'ничего не делайте.',
    copy: 'Скопировать код',
    copied: 'Код скопирован',
    hello: 'Чтобы войти, откройте приложение Usta и нажмите «Telegram».',
    oldTitle: 'Ссылка устарела',
    again: 'Вернитесь в приложение и начните вход ещё раз.',
    cancelled: 'Вход отменён',
    failed: 'Не получилось войти',
  ),
  uz(
    page: 'uz-Latn',
    codeTitle: 'Usta ilovasiga kiriş kodi',
    enter: 'Ilovaga qaytib, kodni kiriting. U 5 daqiqa amal qiladi.',
    secret:
        'Kodni heç kimga aytmang. Agar Usta ilovasiga kirmagan bölsangiz, '
        'heç narsa qilmang.',
    copy: 'Koddan nusxa oliş',
    copied: 'Nusxa olindi',
    hello: 'Kiriş uçun Usta ilovasini oçib, «Telegram» tugmasini bosing.',
    oldTitle: 'Havola eskirgan',
    again: 'Ilovaga qaytib, kirişni boşidan boşlang.',
    cancelled: 'Kiriş bekor qilindi',
    failed: 'Kirib bölmadi',
  ),
  uzCyrl(
    page: 'uz-Cyrl',
    codeTitle: 'Usta иловасига кириш коди',
    enter: 'Иловага қайтиб, кодни киритинг. У 5 дақиқа амал қилади.',
    secret:
        'Кодни ҳеч кимга айтманг. Агар Usta иловасига кирмаган бўлсангиз, '
        'ҳеч нарса қилманг.',
    copy: 'Коддан нусха олиш',
    copied: 'Нусха олинди',
    hello: 'Кириш учун Usta иловасини очиб, «Telegram» тугмасини босинг.',
    oldTitle: 'Ҳавола эскирган',
    again: 'Иловага қайтиб, киришни бошидан бошланг.',
    cancelled: 'Кириш бекор қилинди',
    failed: 'Кириб бўлмади',
  ),
  en(
    page: 'en',
    codeTitle: 'Your Usta sign-in code',
    enter: 'Go back to the app and enter the code. It works for 5 minutes.',
    secret:
        'Never share the code. If you weren’t signing in to Usta, '
        'do nothing.',
    copy: 'Copy the code',
    copied: 'Copied',
    hello: 'To sign in, open the Usta app and tap “Telegram”.',
    oldTitle: 'This link has expired',
    again: 'Go back to the app and start signing in again.',
    cancelled: 'Sign-in cancelled',
    failed: 'Couldn’t sign you in',
  );

  const LoginTexts({
    required this.page,
    required this.codeTitle,
    required this.enter,
    required this.secret,
    required this.copy,
    required this.copied,
    required this.hello,
    required this.oldTitle,
    required this.again,
    required this.cancelled,
    required this.failed,
  });

  /// Язык для тега `html`.
  final String page;
  final String codeTitle;
  final String enter;
  final String secret;
  final String copy;
  final String copied;

  /// Боту написали что-то, кроме ссылки из приложения.
  final String hello;
  final String oldTitle;
  final String again;
  final String cancelled;
  final String failed;

  /// По коду языка: `ru`, `uz_Latn`, `uz_Cyrl`, `en-US`. Незнакомый: русский.
  static LoginTexts of(Object? code) {
    final text = '$code'.toLowerCase();
    if (text.startsWith('uz')) return text.contains('cyrl') ? uzCyrl : uz;
    return text.startsWith('en') ? en : ru;
  }
}
