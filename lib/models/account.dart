import '../ui_kit/ui_kit.dart';
import 'avatar.dart';
import 'master.dart';
import 'master_form.dart';
import 'staff/staff_role.dart';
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
    this.avatar,
    this.master,
    this.masterForm,
    this.block,
    this.staff,
  });

  final int id;
  final UserRole role;

  /// Может быть пустым: при входе по номеру имя не спрашиваем.
  final String name;

  /// Один на обе роли.
  final Avatar? avatar;

  /// Подключённые способы входа и что показать: 9 цифр номера, @имя, почта.
  final Map<LoginProvider, String> logins;

  /// Он же как мастер, каким его видят клиенты. null, пока анкеты нет.
  final Master? master;

  /// Анкета. Есть вместе с [master].
  final MasterForm? masterForm;

  /// Служба закрыла ему доступ. null, если всё хорошо.
  final AccountBlock? block;

  /// Сотрудник сервиса: ему видна панель админа. Права всё равно проверяет
  /// сервер. null у обычного человека.
  final StaffRole? staff;
}

/// За что и до какого времени закрыт доступ. [until] null: бессрочно.
typedef AccountBlock = ({DateTime? until, String reason});
