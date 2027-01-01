import '../../models/staff/log_entry.dart';
import '../../models/staff/staff_role.dart';
import '../paged.dart';
import 'staff.dart';
import 'staff_json.dart';
import 'staff_people.dart';

/// Все сотрудники. Только для админа.
Future<List<StaffMember>> loadTeam() async =>
    staffMembersFromJson(await staff.request('GET', '/staff/team'));

/// Назначает человека или меняет его роль и имя.
Future<void> setStaffMember(
  int userId, {
  required StaffRole role,
  required String name,
  required String reason,
}) => staff.change('PUT', '/staff/team/$userId', {
  'role': role.name,
  'name': name,
  'reason': reason,
});

Future<void> removeStaffMember(int userId, String reason) =>
    staff.change('POST', '/staff/team/$userId/remove', {'reason': reason});

/// Страница журнала, сначала новые. Модератор видит только свои записи.
Future<ListPage<LogEntry>> loadStaffLog(
  Object? before, {
  int? staffId,
  String? action,
}) async => staffPage(
  await staff.request(
    'GET',
    staffPath('/staff/log', {
      'staffId': ?staffId,
      'action': ?action,
      'before': ?before,
    }),
  ),
  logEntryFromJson,
);
