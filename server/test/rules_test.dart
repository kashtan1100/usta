import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:usta_server/db.dart';

import 'helpers.dart';

/// Правила, которые держит сама база.
void main() {
  late Pool<void> db;
  late int client, other, master;

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    client = await addUser(db);
    other = await addUser(db);
    master = await addMaster(db);
  });

  Future<Row?> rating() => db.row(
    'SELECT * FROM master_ratings WHERE master_id = @id',
    {'id': master},
  );
  Future<void> review(int booking, int stars) => db.rows(
    'INSERT INTO reviews (booking_id, stars) VALUES (@id, @stars)',
    {'id': booking, 'stars': stars},
  );
  Future<void> event(int booking, String kind) => db.rows(
    'INSERT INTO rating_events (master_id, booking_id, kind) '
    'VALUES (@master, @id, @kind)',
    {'master': master, 'id': booking, 'kind': kind},
  );

  test('одно время занимает только один клиент', () async {
    final first = await addBooking(db, client: client, master: master);
    await expectLater(
      addBooking(db, client: other, master: master),
      throwsA(isA<ServerException>()),
    );
    // Соседнее окно и другой день свободны.
    await addBooking(db, client: other, master: master, hour: 12);
    await addBooking(db, client: other, master: master, day: 1);
    // Отменили: время снова свободно.
    await db.rows("UPDATE bookings SET status = 'cancelled' WHERE id = @id", {
      'id': first,
    });
    await addBooking(db, client: other, master: master);
  });

  test('сразу двое на одно время: проходит один', () async {
    final results = await Future.wait([
      for (final id in [client, other])
        addBooking(
          db,
          client: id,
          master: master,
        ).then((_) => true, onError: (_) => false),
    ]);
    expect(results.where((ok) => ok), hasLength(1));
  });

  test('к самому себе не записаться', () async {
    await expectLater(
      addBooking(db, client: master, master: master),
      throwsA(isA<ServerException>()),
    );
  });

  test('отзыв только о законченной работе и только один', () async {
    final waiting = await addBooking(db, client: client, master: master);
    await expectLater(review(waiting, 5), throwsA(isA<ServerException>()));
    final done = await addBooking(
      db,
      client: client,
      master: master,
      day: 1,
      status: 'done', //
    );
    await review(done, 5);
    await expectLater(review(done, 1), throwsA(isA<ServerException>()));
  });

  test('рейтинг: оценки и события по правилам из таблицы', () async {
    expect(await rating(), isNull);
    final done = await addBooking(
      db,
      client: client,
      master: master,
      status: 'done', //
    );
    await review(done, 5);
    expect((await rating())!['rating'], 5);

    final missed = await addBooking(
      db,
      client: client,
      master: master,
      day: 1,
      status: 'no_show', //
    );
    await event(missed, 'no_show');
    // (5·1 + 1·3) / (1 + 3)
    expect((await rating())!['rating'], 2);
    expect((await rating())!['no_show'], 1);

    // Правило выключили: рейтинг сразу пересчитан.
    await db.runTx((tx) async {
      await tx.rows(
        "UPDATE rating_rules SET enabled = false WHERE kind = 'no_show'",
      );
      final row = await tx.row(
        'SELECT rating FROM master_ratings WHERE master_id = @id',
        {'id': master},
      );
      expect(row!['rating'], 5);
      await tx.rollback();
    });
  });
}
