import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:usta_server/calls.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/payments.dart';
import 'package:usta_server/server.dart';
import 'package:usta_server/staff.dart';

import 'helpers.dart';

/// Время в Ташкенте. 4 января 2027 года это понедельник.
DateTime at(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2027, 1, day, hour - 5, minute);

/// Клиент, мастер и два сотрудника на чистой базе. Записи на 5 января, 9–12.
class StaffWorld {
  late Pool<void> db;
  late DateTime now;
  late Bank bank;
  late Payments payments;
  late Calls calls;
  late TestClient client, other, master, admin, moderator;
  late int clientId, otherId, masterId, adminId, moderatorId;

  /// Зовёт setUpAll, setUp и tearDownAll за файл тестов.
  void prepare() {
    setUpAll(() async => db = await openTestDatabase());
    tearDownAll(() => db.close());
    setUp(_reset);
  }

  Future<void> _reset() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = at(4, 10);
    bank = Bank();
    payments = Payments(bank, clock: () => now);
    final config = Config.load(overrides: {'DEV': 'true'});
    calls = Calls(db, config, clock: () => now);
    final handler = createHandler(
      db,
      config,
      payments: payments,
      calls: calls,
      clock: () => now,
    );
    Future<int> enter(TestClient app, String phone) async =>
        (await app.signIn(phone))['id'] as int;
    client = TestClient(handler);
    other = TestClient(handler);
    master = TestClient(handler);
    admin = TestClient(handler);
    moderator = TestClient(handler);
    clientId = await enter(client, '901234561');
    otherId = await enter(other, '901234562');
    masterId = await enter(master, '901234563');
    adminId = await enter(admin, '901234564');
    moderatorId = await enter(moderator, '901234565');
    await addStaff(db, adminId, StaffRole.admin);
    await addStaff(db, moderatorId, StaffRole.moderator);
    await master.ok('PUT', '/me/master', {
      'fullName': 'Шерзод Каримов',
      'trades': ['plumber'],
      'experience': 'over9',
      'districts': 'Чиланзар',
      'priceFrom': 150000,
    });
    await master.ok('POST', '/me/works', {
      'title': 'Душевая',
      'category': 'Ванные',
      'image': 'shower',
      'termHours': 120,
      'price': 9000000,
    });
  }

  Future<int> book({TestClient? by, int day = 5, int hour = 9}) async =>
      (await (by ?? client).ok('POST', '/bookings', {
            'masterId': masterId,
            'task': 'Течёт кран',
            'address': 'Чиланзар, дом 12',
            'lat': 41.2756,
            'lng': 69.2034,
            'day': '2027-01-${'$day'.padLeft(2, '0')}',
            'hour': hour,
          }))['id']
          as int;

  Future<Map<String, dynamic>> act(
    TestClient app,
    int id,
    String action, [
    Object? body,
  ]) => app.ok('POST', '/bookings/$id/$action', body);

  Future<int> accepted({TestClient? by, int day = 5, int hour = 9}) async {
    final id = await book(by: by, day: day, hour: hour);
    await act(master, id, 'accept');
    return id;
  }

  /// Принята, и клиент заплатил за проезд [price].
  Future<int> withTravel({int price = 50000, int day = 5}) async {
    await master.ok('PUT', '/me/zones', {
      'zones': [
        {'lat': 41.6, 'lng': 69.6, 'radiusKm': 1},
      ],
      'nearKm': 0,
    });
    final id = await book(day: day);
    await act(master, id, 'offer', {'price': price});
    await act(client, id, 'accept', {'price': price});
    expect(await status(id), 'accepted');
    return id;
  }

  /// Мастер ввёл код и работает. Часы встают на 10:00 дня визита.
  Future<int> working({int day = 5}) async {
    final id = await accepted(day: day);
    await arrive(id, day: day);
    return id;
  }

  Future<void> arrive(int id, {int day = 5}) async {
    now = at(day, 10);
    final code = (await client.ok('GET', '/bookings/$id'))['arrivalCode'];
    await act(master, id, 'arrive', {'code': code});
  }

  /// Клиент согласился на смету и заплатил, мастер ещё работает.
  Future<int> paidWork({
    int day = 5,
    int labor = 800000,
    int materials = 150000,
  }) async {
    final id = await working(day: day);
    final sent = await act(master, id, 'estimate', {
      'pricing': 'fixed',
      'labor': labor,
      'minutes': 120,
      'materials': materials,
      'works': ['Поменять кран'],
    });
    await act(client, id, 'estimate-accept', {
      'estimateId': sent['estimate']['openId'],
      'total': labor + materials,
      'agreeToPay': true,
    });
    return id;
  }

  /// Работа принята, деньги у мастера.
  Future<int> released({
    int day = 5,
    int labor = 800000,
    int materials = 150000,
  }) async {
    final id = await paidWork(day: day, labor: labor, materials: materials);
    await act(client, id, 'finish');
    return id;
  }

  Future<String> status(int id) async =>
      (await db.row('SELECT status FROM bookings WHERE id = @id', {
            'id': id,
          }))!['status']
          as String;

  /// Последний платёж записи.
  Future<Row> payment(int id, [String kind = 'work']) async => (await db.row(
    'SELECT * FROM payments WHERE booking_id = @id AND kind = @kind '
    'ORDER BY id DESC LIMIT 1',
    {'id': id, 'kind': kind},
  ))!;

  /// Что записано в журнал о человеке, заказе или чём угодно ещё.
  Future<List<Row>> log(String action) => db.rows(
    'SELECT * FROM staff_log WHERE action = @action '
    'AND staff_id IN (@admin, @moderator) ORDER BY id',
    {'action': action, 'admin': adminId, 'moderator': moderatorId},
  );
}
