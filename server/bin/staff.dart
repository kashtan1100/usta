import 'dart:io';

import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/http.dart';
import 'package:usta_server/postgres_process.dart';
import 'package:usta_server/staff.dart';

const _help = '''
Сотрудники сервиса. Человек сначала должен войти в приложение по этому номеру.

dart run bin/staff.dart list
dart run bin/staff.dart add 901234567 admin Азиз       роль: admin или moderator
dart run bin/staff.dart remove 901234567''';

/// Назначает и снимает сотрудников с этого компьютера. Нужна для первого
/// админа, остальных назначает уже он.
Future<void> main(List<String> arguments) async {
  final config = Config.load();
  final command = arguments.firstOrNull;
  final role = arguments.length > 3
      ? StaffRole.values.asNameMap()[arguments[2]]
      : null;
  final isKnown = switch (command) {
    'list' => arguments.length == 1,
    'add' => role != null,
    'remove' => arguments.length == 2,
    _ => false,
  };
  if (!isKnown) {
    stdout.writeln(_help);
    exitCode = command == null ? 0 : 1;
    return;
  }
  await PostgresProcess(config).start();
  final db = openDatabase(config);
  try {
    await migrate(db);
    if (command == 'list') {
      for (final person in await loadTeam(db)) {
        stdout.writeln('${person['id']}  ${person['role']}  ${person['name']}');
      }
      return;
    }
    final user = await userByPhone(db, arguments[1]);
    if (user == null) {
      stderr.writeln('По номеру ${arguments[1]} ещё никто не входил.');
      exitCode = 1;
      return;
    }
    const reason = 'Команда на компьютере';
    final now = DateTime.now();
    if (command == 'add') {
      final name = arguments.skip(3).join(' ').trim();
      if (name.isEmpty || name.length > 40) throw ApiError.badRequest;
      await setStaff(db, user, role!, name, by: null, reason: reason, now: now);
      stdout.writeln('$name теперь ${role.name}.');
    } else {
      await removeStaff(db, user, by: null, reason: reason, now: now);
      stdout.writeln('Роль снята.');
    }
  } on ApiError catch (error) {
    stderr.writeln(switch (error.code) {
      'lastAdmin' => 'Это последний админ. Сначала назначьте другого.',
      'personBlocked' => 'Этот человек заблокирован.',
      'notFound' => 'Этот человек не сотрудник.',
      _ => 'Имя нужно от 1 до 40 букв.',
    });
    exitCode = 1;
  } finally {
    await db.close();
  }
}
