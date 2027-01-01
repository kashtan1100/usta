import '../models/account.dart';
import 'api.dart';
import 'json.dart';
import 'language.dart';

/// Какие способы входа открыты. [onComputer]: подключены, но работают только
/// на том компьютере, где запущен сервер.
typedef ReadyLogins = ({
  Set<LoginProvider> ready,
  Set<LoginProvider> onComputer,
});

/// Начатый вход. Любой способ заканчивается кодом: его присылает СМС или бот
/// в Telegram, а после входа в Google он виден в браузере.
class LoginAttempt {
  LoginAttempt({
    required this.id,
    required this.provider,
    this.phone,
    this.url,
    this.devCode,
  });

  final String id;
  final LoginProvider provider;

  /// 9 цифр после +998, только для входа по номеру.
  final String? phone;

  /// Что открыть: бота или страницу Google.
  final Uri? url;

  /// Код в тестовом режиме сервера, когда СМС не отправляется.
  final String? devCode;

  final DateTime _started = DateTime.now();

  /// Когда можно просить новый код на этот номер.
  Duration get resendIn {
    final passed = DateTime.now().difference(_started).inSeconds;
    final left = Auth.resendDelay - Duration(seconds: passed);
    return left.isNegative ? Duration.zero : left;
  }
}

/// Начало входа. Код проверяет `session.signIn`.
abstract final class Auth {
  /// Сколько ждать до повторной отправки. Проверяет это сервер.
  static const resendDelay = Duration(seconds: 60);

  /// Какие способы подключены на сервере.
  static Future<ReadyLogins> methods() async {
    final json = await api.send('GET', '/auth/methods') as Json;
    final onComputer = json['onComputer'] as List? ?? const [];
    return (
      ready: {
        for (final provider in LoginProvider.values)
          if (json[provider.name] == true) provider,
      },
      onComputer: {
        for (final provider in LoginProvider.values)
          if (onComputer.contains(provider.name)) provider,
      },
    );
  }

  /// [phone] нужен только для входа по номеру.
  static Future<LoginAttempt> start(
    LoginProvider provider, {
    String? phone,
  }) async {
    final json = await api.send(
      'POST',
      '/auth/start',
      body: {
        'provider': provider.name,
        'phone': ?phone,
        // На этом языке ответит бот или страница с кодом.
        'lang': '${language.current.locale}',
      },
    );
    final url = json['url'] as String?;
    return LoginAttempt(
      id: json['loginId'] as String,
      provider: provider,
      phone: phone,
      url: url == null ? null : Uri.parse(url),
      devCode: json['devCode'] as String?,
    );
  }
}
