import 'dart:convert';
import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/http.dart';
import 'package:usta_server/server.dart';
import 'package:usta_server/staff.dart';

import 'helpers.dart';

void main() {
  late Pool<void> db;
  late DateTime now;
  late TestClient admin, moderator, person;
  late int adminId, moderatorId, personId;

  TestClient open({bool isNetwork = false}) => TestClient(
    createHandler(
      db,
      Config.load(overrides: {'DEV': 'true', 'OPEN_TO_NETWORK': '$isNetwork'}),
      clock: () => now,
    ),
  );

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    now = DateTime.utc(2027, 1, 4, 5);
    admin = open();
    moderator = open();
    person = open();
    adminId = (await admin.signIn('901234561'))['id'] as int;
    moderatorId = (await moderator.signIn('901234562'))['id'] as int;
    personId = (await person.signIn('901234563'))['id'] as int;
    await addStaff(db, adminId, StaffRole.admin);
    await addStaff(db, moderatorId, StaffRole.moderator);
  });

  Map<String, Object?> role(String role, [String name = 'Азиз']) => {
    'role': role,
    'name': name,
    'reason': 'Новый сотрудник',
  };

  Future<List<Row>> log() => db.rows(
    'SELECT * FROM staff_log WHERE user_id IN (@a, @m, @p) ORDER BY id',
    {'a': adminId, 'm': moderatorId, 'p': personId},
  );

  group('роли', () {
    /// Все адреса этапа: метод, путь, тело и только ли для админа.
    final routes = <(String, String, Object?, bool)>[
      ('GET', '/staff/me', null, false),
      ('GET', '/staff/log', null, false),
      ('GET', '/staff/team', null, true),
      ('PUT', '/staff/team/1', role('admin'), true),
      ('POST', '/staff/team/1/remove', {'reason': 'Уволился'}, true),
    ];

    test('без роли и без входа панель закрыта', () async {
      for (final (method, path, body, _) in routes) {
        expect(await open().fail(method, path, body), 'unauthorized');
        expect(await person.fail(method, path, body), 'staffOnly');
      }
    });

    test('модератору закрыто то, что для админа', () async {
      for (final (method, path, body, isAdmin) in routes) {
        if (isAdmin) {
          expect(await moderator.fail(method, path, body), 'adminOnly');
        } else {
          await moderator.ok(method, path, body);
        }
      }
    });

    test('роль видна в аккаунте', () async {
      expect((await admin.ok('GET', '/me'))['staff'], 'admin');
      expect((await moderator.ok('GET', '/me'))['staff'], 'moderator');
      expect((await person.ok('GET', '/me'))['staff'], isNull);
      expect((await moderator.ok('GET', '/staff/me'))['role'], 'moderator');
    });

    test('сняли с роли: следующий запрос уже не проходит', () async {
      await admin.ok('POST', '/staff/team/$moderatorId/remove', {
        'reason': 'Уволился',
      });
      expect(await moderator.fail('GET', '/staff/me'), 'staffOnly');
      // Повтор не ошибка и второй строки в журнале не оставляет.
      await admin.ok('POST', '/staff/team/$moderatorId/remove', {
        'reason': 'Уволился',
      });
      expect(await log(), hasLength(1));
    });

    test('свои дела', () {
      final Staff staff = (id: 5, role: StaffRole.admin, name: 'Азиз');
      checkNotOwn(staff, [1, null, 2]);
      expect(
        () => checkNotOwn(staff, [1, 5]),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'ownCase')),
      );
    });
  });

  group('состав', () {
    test('админ назначает, меняет роль и снимает', () async {
      final team = await admin.ok(
        'PUT',
        '/staff/team/$personId',
        role('moderator'),
      );
      expect([
        for (final item in team['items'] as List) (item['id'], item['role']),
      ], contains((personId, 'moderator')));
      await person.ok('GET', '/staff/me');
      await admin.ok('PUT', '/staff/team/$personId', role('moderator'));
      await admin.ok('PUT', '/staff/team/$personId', role('admin'));
      await person.ok('GET', '/staff/team');

      final rows = await log();
      expect([for (final row in rows) row['action']], ['team.set', 'team.set']);
      expect(rows.first['before'], isNull);
      expect(rows.last['before'], {'role': 'moderator', 'name': 'Азиз'});
      expect(rows.last['after'], {'role': 'admin', 'name': 'Азиз'});
      expect(rows.last['reason'], 'Новый сотрудник');
      expect(rows.last['staff_id'], adminId);
      expect(rows.last['at'], now);
    });

    test('снятого можно назначить снова', () async {
      await admin.ok('POST', '/staff/team/$moderatorId/remove', {
        'reason': 'Отпуск',
      });
      now = now.add(const Duration(days: 1));
      await admin.ok('PUT', '/staff/team/$moderatorId', role('moderator'));
      await moderator.ok('GET', '/staff/me');
    });

    test('последнего админа не снять и не понизить', () async {
      expect(
        await admin.fail('POST', '/staff/team/$adminId/remove', {
          'reason': 'Ухожу',
        }),
        'lastAdmin',
      );
      expect(
        await admin.fail('PUT', '/staff/team/$adminId', role('moderator')),
        'lastAdmin',
      );
      // Сменить себе имя можно.
      await admin.ok('PUT', '/staff/team/$adminId', role('admin', 'Бахром'));
    });

    test('два админа не снимут друг друга одновременно', () async {
      await db.rows("UPDATE staff SET role = 'admin' WHERE user_id = @id", {
        'id': moderatorId,
      });
      const body = {'reason': 'Спор'};
      final answers = await Future.wait([
        admin.send('POST', '/staff/team/$moderatorId/remove', body),
        moderator.send('POST', '/staff/team/$adminId/remove', body),
      ]);
      expect(answers.where((answer) => answer.$1 == 200), hasLength(1));
      final left = await db.rows(
        "SELECT id FROM active_staff WHERE role = 'admin'",
      );
      expect(left, hasLength(1));
    });

    test('без причины, с чужой ролью и неизвестного человека', () async {
      final path = '/staff/team/$personId';
      expect(
        await admin.fail('PUT', path, {...role('moderator'), 'reason': ' а '}),
        'reasonRequired',
      );
      expect(await admin.fail('PUT', path, role('owner')), 'badRequest');
      expect(
        await admin.fail('PUT', '/staff/team/999999999', role('moderator')),
        'notFound',
      );
      expect(
        await admin.fail('POST', '$path/remove', {'reason': 'Уволился'}),
        'notFound',
      );
      expect(await log(), isEmpty);
    });

    test('заблокированного не назначить', () async {
      await addBlock(db, personId, from: now);
      expect(
        await admin.fail('PUT', '/staff/team/$personId', role('moderator')),
        'personBlocked',
      );
    });

    test('команда на компьютере пишет в журнал без сотрудника', () async {
      await setStaff(
        db,
        personId,
        StaffRole.admin,
        'Азиз',
        by: null,
        reason: 'Команда на компьютере',
        now: now,
      );
      await person.ok('GET', '/staff/team');
      final shown = await admin.ok(
        'GET',
        '/staff/log?target=staff&targetId=$personId',
      );
      expect((shown['items'] as List).single['by'], isNull);
      expect(await userByPhone(db, '901234563'), personId);
      expect(await userByPhone(db, '901234500'), isNull);
    });
  });

  group('журнал', () {
    Future<void> write(Staff staff, int target) => logStaff(
      db,
      staff,
      action: 'test',
      target: 'user',
      targetId: target,
      userId: target,
      after: {'at': now},
      reason: 'Проверка',
      at: now,
    );

    test('изменить и стереть нельзя даже запросом в базу', () async {
      await write((id: adminId, role: StaffRole.admin, name: 'А'), personId);
      for (final sql in [
        "UPDATE staff_log SET reason = ''",
        'DELETE FROM staff_log',
        'TRUNCATE staff_log',
      ]) {
        await expectLater(db.execute(sql), throwsA(isA<ServerException>()));
      }
      // Человека удалили, а строка осталась.
      final id = personId;
      await db.rows('DELETE FROM users WHERE id = @id', {'id': id});
      expect(await log(), hasLength(1));
    });

    test('модератор видит только свои действия', () async {
      await write((id: adminId, role: StaffRole.admin, name: 'А'), personId);
      await write((
        id: moderatorId,
        role: StaffRole.moderator,
        name: 'М',
      ), personId);
      final path = '/staff/log?target=user&targetId=$personId';
      final all = (await admin.ok('GET', path))['items'] as List;
      expect(all, hasLength(2));
      expect(all.first['by'], {
        'id': moderatorId,
        'name': 'М',
        'role': 'moderator',
      });
      expect(all.first['after'], {'at': '2027-01-04T05:00:00.000Z'});
      // Чужой номер в запросе модератору не помогает.
      final own = await moderator.ok('GET', '$path&staffId=$adminId');
      expect((own['items'] as List).single['by']['id'], moderatorId);
    });

    test('листается по страницам', () async {
      for (var i = 0; i < pageSize + 3; i++) {
        await write((id: adminId, role: StaffRole.admin, name: 'А'), personId);
      }
      final path = '/staff/log?staffId=$adminId';
      final first = await admin.ok('GET', path);
      final second = await admin.ok('GET', '$path&before=${first['next']}');
      expect(first['items'], hasLength(pageSize));
      expect(second['items'], hasLength(3));
      expect(second['next'], isNull);
    });
  });

  group('блокировка', () {
    test('открыты только свой аккаунт и выход', () async {
      final until = now.add(const Duration(days: 7));
      await addBlock(db, personId, from: now, until: until);
      for (final (method, path) in [
        ('PATCH', '/me'),
        ('PUT', '/me/master'),
        ('GET', '/bookings'),
        ('POST', '/bookings'),
        ('GET', '/chats'),
        ('POST', '/chats/master/1/messages'),
        ('POST', '/calls'),
        ('GET', '/me/earnings'),
        ('POST', '/files?kind=avatar'),
        ('DELETE', '/me/avatar'),
        ('POST', '/auth/link'),
        ('GET', '/staff/me'),
      ]) {
        final (status, json) = await person.send(method, path, {});
        expect((status, json['error']), (403, 'blocked'), reason: path);
        expect(json['until'], until.toIso8601String());
        expect(json['reason'], 'Грубость');
        expect('$json', isNot(contains('заметка')));
      }
      final me = await person.ok('GET', '/me');
      expect(me['blocked'], {
        'until': until.toIso8601String(),
        'reason': 'Грубость',
      });
      await person.ok('POST', '/auth/signout');
      await db.execute('TRUNCATE logins');
      // Войти снова можно: иначе не написать в поддержку.
      expect((await person.signIn('901234563'))['blocked'], isNotNull);
      expect(await person.fail('GET', '/bookings'), 'blocked');
    });

    test('срок вышел: всё открыто само', () async {
      await addBlock(
        db,
        personId,
        from: now,
        until: now.add(const Duration(days: 7)),
      );
      now = now.add(const Duration(days: 7));
      expect((await person.ok('GET', '/me'))['blocked'], isNull);
      await person.ok('GET', '/chats');
    });

    test('бессрочная не кончается, снятая не действует', () async {
      await addBlock(db, personId, from: now);
      now = now.add(const Duration(days: 4000));
      final (_, json) = await person.send('GET', '/chats');
      expect(json, containsPair('until', null));
      await db.rows(
        'UPDATE user_blocks SET lifted_at = @now::timestamptz '
        'WHERE user_id = @id',
        {'now': now, 'id': personId},
      );
      await person.ok('GET', '/chats');
    });

    test('двух действующих сразу не бывает', () async {
      await addBlock(db, personId, from: now);
      await expectLater(
        addBlock(db, personId, from: now.add(const Duration(days: 1))),
        throwsA(isA<ServerException>()),
      );
    });

    test('соединение для звонков не открыть', () async {
      final server = await serve(person.handler, '127.0.0.1', 0);
      addTearDown(() => server.close(force: true));
      await addBlock(db, personId, from: now);
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/calls/socket',
      );
      socket.add(jsonEncode({'token': person.token, 'device': 'окно'}));
      expect(await socket.toList(), isEmpty);
      expect((socket.closeCode, socket.closeReason), (4401, 'blocked'));
    });
  });

  test('сервер открыт в сеть: код сотрудника в ответ не попадает', () async {
    await db.execute('TRUNCATE logins');
    final network = open(isNetwork: true);
    Future<Row> start(TestClient app, String phone) =>
        app.ok('POST', '/auth/start', {'provider': 'phone', 'phone': phone});
    expect(await start(network, '901234561'), isNot(contains('devCode')));
    expect(await start(network, '901234563'), contains('devCode'));
    expect(await start(open(), '901234562'), contains('devCode'));
  });
}
