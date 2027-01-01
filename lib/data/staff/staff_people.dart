import '../../models/master_form.dart';
import '../../models/staff/person.dart';
import '../../models/trade.dart';
import '../json.dart';
import '../paged.dart';
import 'staff.dart';
import 'staff_json.dart';

/// Кого показать в списке людей. Имена те же, что на сервере.
enum PeopleFilter {
  all,
  client,
  master,
  staff,
  blocked;

  String get labelKey => 'staff.people.$name';
}

/// Страница поиска. [query]: часть имени, номер в базе или телефон целиком.
Future<ListPage<PersonRow>> loadPeople(
  Object? before, {
  String query = '',
  PeopleFilter filter = PeopleFilter.all,
}) async {
  final json = await staff.request(
    'GET',
    staffPath('/staff/users', {
      if (query.trim().isNotEmpty) 'q': query.trim(),
      ...switch (filter) {
        PeopleFilter.all => const {},
        PeopleFilter.blocked => const {'blocked': 'true'},
        _ => {'role': filter.name},
      },
      'before': ?before,
    }),
  );
  return staffPage(json, personRowFromJson);
}

Future<Person> loadPerson(int id) async =>
    personFromJson(await staff.request('GET', '/staff/users/$id') as Json);

/// Телефон и почта целиком. Просмотр остаётся в журнале.
Future<List<PersonLogin>> openContacts(int id, String reason) async {
  final json = await staff.change('POST', '/staff/users/$id/contacts', {
    'reason': reason,
  });
  return personLoginsFromJson(json['identities']);
}

Future<void> renamePerson(int id, String name, String reason) =>
    staff.change('PATCH', '/staff/users/$id', {'name': name, 'reason': reason});

Future<void> setAvatarHidden(
  int id, {
  required bool isHidden,
  required String reason,
}) => staff.change('POST', '/staff/users/$id/avatar', {
  'hidden': isHidden,
  'reason': reason,
});

/// Что станет с заказами. [days] null: блокировка без срока.
Future<BlockPlan> previewBlock(int id, {required int? days}) async =>
    blockPlanFromJson(
      await staff.request(
        'GET',
        staffPath('/staff/users/$id/block-preview', {'days': ?days}),
      ) as Json,
    );

/// [reason] прочитает сам человек, [note] только сотрудники.
Future<void> blockPerson(
  int id, {
  required int? days,
  required String reason,
  String note = '',
}) => staff.change('POST', '/staff/users/$id/block', {
  'days': days,
  'reason': reason,
  if (note.isNotEmpty) 'note': note,
});

Future<void> unblockPerson(int id, String reason) =>
    staff.change('POST', '/staff/users/$id/unblock', {'reason': reason});

/// Заметка видна только сотрудникам, в журнале человека или заказа.
Future<void> addStaffNote({
  required bool isBooking,
  required int id,
  required String text,
}) => staff.change('POST', '/staff/notes', {
  'target': isBooking ? 'booking' : 'user',
  'id': id,
  'text': text,
});

/// Поправленная анкета. Цены мастер меняет только сам.
Future<void> editMaster(
  int id, {
  required String fullName,
  required Set<Trade> trades,
  required bool otherTrade,
  required Experience? experience,
  required String districts,
  required String about,
  required String reason,
}) => staff.change('PATCH', '/staff/masters/$id', {
  'fullName': fullName,
  'trades': [for (final trade in trades) trade.name],
  'otherTrade': otherTrade,
  'experience': ?experience?.name,
  'districts': districts,
  'about': about,
  'reason': reason,
});

/// Снимает паузу за отказы раньше срока.
Future<void> unpauseMaster(int id, String reason) =>
    staff.change('POST', '/staff/masters/$id/unpause', {'reason': reason});

Future<void> editWork(
  int id, {
  required String title,
  required String category,
  required int termHours,
  required int price,
  required List<String> done,
  required String reason,
}) => staff.change('PATCH', '/staff/works/$id', {
  'title': title,
  'category': category,
  'termHours': termHours,
  'price': price,
  'done': done,
  'reason': reason,
});

/// Скрытую работу видят только мастер и сотрудники.
Future<void> setWorkHidden(
  int id, {
  required bool isHidden,
  required String reason,
}) => staff.change('POST', '/staff/works/$id/${isHidden ? 'hide' : 'show'}', {
  'reason': reason,
});

/// Адрес с параметрами: знаки в имени не сломают его.
String staffPath(String path, Map<String, Object> query) => query.isEmpty
    ? path
    : '$path?${Uri(queryParameters: {for (final MapEntry(:key, :value) in query.entries) key: '$value'}).query}';

/// Страница списка из ответа сервера.
ListPage<T> staffPage<T>(dynamic json, T Function(Json json) read) => (
  items: [for (final item in json['items'] as List) read(item as Json)],
  next: json['next'],
);
