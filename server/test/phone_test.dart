import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Номер телефона в записи: кому и когда сервер его показывает.
void main() {
  late Pool<void> db;
  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());

  test(
    'номер видят только стороны и только пока договорённость в силе',
    () async {
      final handler = createHandler(
        db,
        Config.load(overrides: {'DEV': 'true'}),
        clock: () => DateTime.utc(2029, 12, 30),
      );
      final client = TestClient(handler);
      final master = TestClient(handler);
      final other = TestClient(handler);
      final clientId = (await client.signIn('901234561'))['id'] as int;
      final masterId =
          (await master.signIn('901234563', role: 'master'))['id'] as int;
      await other.signIn('901234562');
      await master.ok('PUT', '/me/master', {
        'fullName': 'Шерзод Каримов',
        'trades': ['plumber'],
        'experience': 'over9',
        'districts': 'Чиланзар',
        'priceFrom': 150000,
      });
      final id = await addBooking(db, client: clientId, master: masterId);

      Future<Object?> phone(TestClient by) async =>
          (await by.ok('GET', '/bookings/$id'))['phone'];
      Future<void> set(String status) => db.rows(
        'UPDATE bookings SET status = @status WHERE id = @id',
        {'id': id, 'status': status},
      );

      expect((await phone(client), await phone(master)), (null, null));
      await set('accepted');
      expect(
        (await phone(client), await phone(master)),
        ('901234563', '901234561'),
      );
      expect(await other.fail('GET', '/bookings/$id'), 'notFound');
      await set('cancelled');
      expect((await phone(client), await phone(master)), (null, null));

      // Вошёл не по номеру: звонить некуда.
      await set('accepted');
      await db.rows('DELETE FROM identities WHERE user_id = @id', {
        'id': masterId,
      });
      expect(await phone(client), null);
    },
  );
}
