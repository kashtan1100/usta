import '../models/master_form.dart';
import '../models/user_role.dart';

/// Кто вошёл и в какой роли. Живёт в памяти: после перезапуска всё пусто.
final session = Session();

class Session {
  /// null, пока роль не выбрали. Каталог работает и без неё.
  UserRole? role;

  /// Номер, который подтвердили кодом: 9 цифр после +998.
  /// Показывать через `t.phone(...)`. null, если не входили.
  String? phone;

  /// Анкета мастера, сохраняется по ходу заполнения.
  MasterForm masterForm = const MasterForm();

  bool get isSignedIn => phone != null;

  void signOut() {
    role = null;
    phone = null;
    masterForm = const MasterForm();
  }
}
