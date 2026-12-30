import 'config.dart';

/// Отправляет СМС. [phone]: 9 цифр после +998.
typedef SmsSender = Future<void> Function(String phone, String text);

/// ЗАГЛУШКА: СМС-сервиса пока нет. Подключать здесь: вернуть функцию, которая
/// отправляет [SmsSender], а ключ сервиса взять из [config].
///
/// null значит «не подключено». Тогда вход по телефону работает только при
/// `DEV=true`: код виден прямо в приложении.
SmsSender? smsFrom(Config config) => null;
