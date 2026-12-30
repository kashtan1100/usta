/// ТЕСТОВАЯ ЗАГЛУШКА вместо сервера. СМС не отправляется, подходит любой код,
/// кроме [wrongCode]. Настоящий вход подключать здесь: экраны вызывают только
/// [sendCode] и [checkCode], их менять не придётся.
///
/// Номер везде передаём как 9 цифр после +998.
abstract final class Auth {
  /// Сколько ждать до повторной отправки.
  static const resendDelay = Duration(seconds: 60);

  /// С этим кодом можно посмотреть, как выглядит ошибка.
  static const wrongCode = '0000';

  // TODO: просить сервер отправить СМС.
  static Future<void> sendCode(String phone) async {}

  // TODO: проверять код на сервере.
  static Future<bool> checkCode(String phone, String code) async =>
      code != wrongCode;
}
