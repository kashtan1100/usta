import '../ui_kit/ui_kit.dart';
import 'master.dart';
import 'master_form.dart';
import 'user_role.dart';

/// Способы входа. Подпись в переводах: `account.<имя>`.
enum LoginProvider {
  phone(AppIcons.phone),
  telegram(AppIcons.telegram),
  google(AppIcons.google);

  const LoginProvider(this.icon);

  final AppIcons icon;

  String get labelKey => 'account.$name';
}

/// Кто вошёл, как его знает сервер.
class Account {
  const Account({
    required this.id,
    required this.role,
    required this.name,
    required this.logins,
    this.master,
    this.masterForm,
  });

  final int id;
  final UserRole role;

  /// Может быть пустым: при входе по номеру имя не спрашиваем.
  final String name;

  /// Подключённые способы входа и что показать: 9 цифр номера, @имя, почта.
  final Map<LoginProvider, String> logins;

  /// Он же как мастер, каким его видят клиенты. null, пока анкеты нет.
  final Master? master;

  /// Анкета. Есть вместе с [master].
  final MasterForm? masterForm;
}
