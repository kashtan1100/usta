import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/places.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Избранное, места, точка мастера и кто видит адрес записи.
void main() {
  late Pool<void> db;
  late DateTime now;
  late TestClient client, other, master;
  late int masterId;

  const form = {
    'fullName': 'Шерзод Каримов',
    'trades': ['plumber'],
    'experience': 'over9',
    'districts': 'Чиланзар',
    'priceFrom': 150000,
  };
  const home = {
    'title': 'Дом',
    'address': 'Чиланзар, 9-й квартал, дом 12',
    'details': 'подъезд 3, кв. 45',
    'lat': 41.285678,
    'lng': 69.204321,
  };
  const work = {'title': 'Работа', 'address': 'Амира Темура, 1'};

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    // Понедельник, 10 утра в Ташкенте.
    now = DateTime.utc(2027, 1, 4, 5);
    final handler = createHandler(
      db,
      Config.load(overrides: {'DEV': 'true'}),
      clock: () => now,
    );
    client = TestClient(handler);
    other = TestClient(handler);
    master = TestClient(handler);
    await client.signIn('901234561');
    await other.signIn('901234562');
    masterId = (await master.signIn('901234563', role: 'master'))['id'] as int;
    await master.ok('PUT', '/me/master', form);
    await master.ok('POST', '/me/works', {
      'title': 'Душевая',
      'category': 'Ванные',
      'image': 'shower',
      'termHours': 120,
      'price': 9000000,
    });
  });

  /// Запрос, на который сервер отвечает списком.
  Future<List<dynamic>> list(
    TestClient app,
    String method,
    String path, [
    Object? body,
  ]) async {
    final response = await app.handler(
      Request(
        method,
        Uri.parse('http://localhost:8090$path'),
        headers: {'authorization': 'Bearer ${app.token}'},
        body: body == null ? null : jsonEncode(body),
      ),
    );
    final text = await response.readAsString();
    if (response.statusCode != 200) throw StateError('$method $path: $text');
    return jsonDecode(text) as List;
  }

  group('избранное', () {
    test('добавить, повторить, убрать', () async {
      expect(await list(client, 'GET', '/me/favorites'), isEmpty);
      final path = '/me/favorites/$masterId';
      expect(await list(client, 'PUT', path), [masterId]);
      expect(await list(client, 'PUT', path), [masterId]);
      expect(await list(client, 'GET', '/me/favorites'), [masterId]);
      expect(await list(client, 'DELETE', path), isEmpty);
      expect(await list(client, 'DELETE', path), isEmpty);
    });

    test('сначала добавленные последними', () async {
      final second = await addMaster(db);
      await list(client, 'PUT', '/me/favorites/$masterId');
      expect(await list(client, 'PUT', '/me/favorites/$second'), [
        second,
        masterId,
      ]);
    });

    test('у каждого своё, без входа и несуществующего нельзя', () async {
      await list(client, 'PUT', '/me/favorites/$masterId');
      expect(await list(other, 'DELETE', '/me/favorites/$masterId'), isEmpty);
      expect(await list(client, 'GET', '/me/favorites'), [masterId]);
      expect(await client.fail('PUT', '/me/favorites/999999'), 'notFound');
      expect(
        await client.fail('PUT', '/me/favorites/99999999999999999999'),
        'notFound',
      );
      final guest = TestClient(client.handler);
      for (final method in ['GET', 'PUT', 'DELETE']) {
        expect(
          await guest.fail(
            method,
            '/me/favorites${method == 'GET' ? '' : '/$masterId'}',
          ),
          'unauthorized',
        );
      }
    });
  });

  group('места', () {
    test('первым стоит последнее выбранное', () async {
      final first = await list(client, 'POST', '/me/places', home);
      expect(first.single, {...home, 'id': first.single['id']});
      final both = await list(client, 'POST', '/me/places', work);
      expect([for (final place in both) place['title']], ['Работа', 'Дом']);
      // Без карты места хватает и со словами.
      expect(both.first['lat'], isNull);
      expect(both.first['details'], '');

      final id = first.single['id'];
      final used = await list(client, 'POST', '/me/places/$id/use');
      expect([for (final place in used) place['title']], ['Дом', 'Работа']);

      // Правка порядок не меняет.
      final changed = await list(
        client,
        'PUT',
        '/me/places/${both.first['id']}',
        {...work, 'title': 'Офис'},
      );
      expect([for (final place in changed) place['title']], ['Дом', 'Офис']);
      expect(await list(client, 'DELETE', '/me/places/$id'), hasLength(1));
    });

    test('повтор не добавляет второе такое же', () async {
      await list(client, 'POST', '/me/places', home);
      await list(client, 'POST', '/me/places', work);
      await list(client, 'POST', '/me/places', work);
      final again = await list(client, 'POST', '/me/places', home);
      expect([for (final place in again) place['title']], ['Дом', 'Работа']);
      // Сразу два запроса тоже.
      await Future.wait([
        for (var i = 0; i < 3; i++)
          list(client, 'POST', '/me/places', {...home, 'title': 'Дача'}),
      ]);
      expect(await list(client, 'GET', '/me/places'), hasLength(3));
    });

    test('чужое не видно и не изменить', () async {
      final own = await list(client, 'POST', '/me/places', home);
      final path = '/me/places/${own.single['id']}';
      expect(await list(other, 'GET', '/me/places'), isEmpty);
      expect(await other.fail('PUT', path, work), 'notFound');
      expect(await other.fail('POST', '$path/use'), 'notFound');
      expect(await other.fail('DELETE', path), 'notFound');
      expect(await list(client, 'GET', '/me/places'), own);

      final guest = TestClient(client.handler);
      expect(await guest.fail('GET', '/me/places'), 'unauthorized');
      expect(await guest.fail('POST', '/me/places', home), 'unauthorized');
      expect(await guest.fail('PUT', path, home), 'unauthorized');
      expect(await guest.fail('DELETE', path), 'unauthorized');
    });

    test('неправильное не принимаем', () async {
      for (final wrong in [
        {'address': ''},
        {'address': 'я' * 151},
        {'details': 'я' * 101},
        {'lat': 91},
        {'lng': '69'},
        {'lat': null},
      ]) {
        expect(
          await client.fail('POST', '/me/places', {...home, ...wrong}),
          'badRequest',
          reason: '$wrong',
        );
      }
    });

    test('не больше предела', () async {
      for (var i = 0; i < maxPlaces; i++) {
        await list(client, 'POST', '/me/places', {...work, 'title': '$i'});
      }
      expect(await client.fail('POST', '/me/places', home), 'tooManyPlaces');
    });
  });

  group('точка мастера', () {
    const exact = {'lat': 41.285678, 'lng': 69.204321};

    test('сам видит точно, остальные до километра', () async {
      final before = await other.ok('GET', '/masters/$masterId');
      expect(before['point'], isNull);
      final me = await master.ok('PUT', '/me/master', {...form, ...exact});
      expect(me['master']['point'], exact);
      expect((await master.ok('GET', '/me'))['master']['point'], exact);

      const rough = {'lat': 41.29, 'lng': 69.2};
      // Даже сам мастер в каталоге видит то же, что и все.
      for (final app in [client, master, TestClient(client.handler)]) {
        final json = await app.ok('GET', '/masters/$masterId');
        expect(json['point'], rough);
        expect(jsonEncode(json), isNot(contains('41.285')));
      }
      final catalog = await list(client, 'GET', '/masters');
      expect(catalog.single['point'], rough);
      expect(jsonEncode(catalog), isNot(contains('41.285')));
    });

    test('приложение без карты точку не стирает, пустая стирает', () async {
      await master.ok('PUT', '/me/master', {...form, ...exact});
      var me = await master.ok('PUT', '/me/master', form);
      expect(me['master']['point'], exact);
      me = await master.ok('PUT', '/me/master', {
        ...form,
        'lat': null,
        'lng': null,
      });
      expect(me['master']['point'], isNull);
      expect(
        await master.fail('PUT', '/me/master', {...form, 'lat': 41.2}),
        'badRequest',
      );
    });
  });

  group('адрес записи', () {
    const address = 'Чиланзар, дом 12, подъезд 3, кв. 45';
    const point = {'lat': 41.285678, 'lng': 69.204321};

    Future<int> book({int hour = 9, bool onMap = true}) async =>
        (await client.ok('POST', '/bookings', {
              'masterId': masterId,
              'task': 'Течёт кран',
              'address': address,
              if (onMap) ...point,
              'day': '2027-01-05',
              'hour': hour,
            }))['id']
            as int;

    /// Всё, откуда мастер может получить эту запись.
    Future<List<Map<String, dynamic>>> seenByMaster(int id) async {
      final found = [
        await master.ok('GET', '/bookings/$id'),
        for (final json in [
          ...await list(master, 'GET', '/bookings'),
          ...(await master.ok(
                'GET',
                '/bookings/month?side=master&month=2027-01',
              ))['items']
              as List,
          ...(await master.ok('GET', '/bookings/history?side=master'))['items']
              as List,
        ])
          if (json['id'] == id) json as Map<String, dynamic>,
      ];
      expect(found.length, greaterThan(1));
      return found;
    }

    Future<void> expectHidden(int id, {Object? area}) async {
      for (final json in await seenByMaster(id)) {
        expect(json['address'], '');
        expect(json['point'], isNull);
        expect(json['area'], area);
        final text = jsonEncode(json);
        expect(text, isNot(contains('кв. 45')));
        expect(text, isNot(contains('41.285')));
        expect(text, isNot(contains('69.204')));
      }
    }

    Future<void> expectShown(int id) async {
      for (final json in await seenByMaster(id)) {
        expect(json['address'], address);
        expect(json['point'], point);
        expect(json['area'], isNull);
      }
    }

    test('до ответа район, после приёма всё', () async {
      final id = await book();
      await expectHidden(id, area: {'lat': 41.29, 'lng': 69.2});
      // Клиенту своё видно всегда.
      final own = await client.ok('GET', '/bookings/$id');
      expect(own['address'], address);
      expect(own['point'], point);

      // И в самом ответе на «Принять».
      final accepted = await master.ok('POST', '/bookings/$id/accept');
      expect(accepted['address'], address);
      expect(accepted['point'], point);
      await expectShown(id);

      // Отменили: снова ничего.
      await client.ok('POST', '/bookings/$id/cancel');
      await expectHidden(id);
    });

    test('подбирают другое время: мастеру тоже только район', () async {
      final id = await book();
      final rival = (await other.ok('POST', '/bookings', {
        'masterId': masterId,
        'task': 'Засор',
        'address': 'Амира Темура, 1',
        'day': '2027-01-05',
        'hour': 9,
      }))['id'];
      await master.ok('POST', '/bookings/$rival/accept');
      final moving = await master.ok('GET', '/bookings/$id');
      expect(moving['status'], 'moving');
      expect(moving['phone'], isNull);
      await expectHidden(id, area: {'lat': 41.29, 'lng': 69.2});
    });

    test(
      'до приёма мастер не узнает адрес, точку и телефон ниоткуда',
      () async {
        // Одна запись принята, вторая на тот же день ещё ждёт: приложение
        // показывает их на одной карте.
        final taken = await book();
        await master.ok('POST', '/bookings/$taken/accept');
        final id =
            ((await other.ok('POST', '/bookings', {
                  'masterId': masterId,
                  'task': 'Засор',
                  'address': 'Юнусабад, дом 77',
                  'lat': 41.367891,
                  'lng': 69.287654,
                  'day': '2027-01-05',
                  'hour': 12,
                }))['id'])
                as int;
        final answers = [
          jsonEncode(await master.ok('GET', '/bookings/$id')),
          jsonEncode(await list(master, 'GET', '/bookings')),
          jsonEncode(await master.ok('GET', '/chats')),
          jsonEncode(
            await master.ok('GET', '/bookings/month?side=master&month=2027-01'),
          ),
          jsonEncode(await master.ok('GET', '/me/schedule')),
        ];
        for (final text in answers) {
          for (final secret in ['дом 77', '41.367', '69.287', '901234562']) {
            expect(text, isNot(contains(secret)));
          }
        }
        expect((jsonDecode(answers.first) as Map)['area'], {
          'lat': 41.37,
          'lng': 69.29,
        });
      },
    );

    test('после отказа скрыто, у клиента осталось', () async {
      final id = await book();
      final declined = await master.ok('POST', '/bookings/$id/decline');
      expect(declined['address'], '');
      expect(declined['point'], null);
      await expectHidden(id);
      expect((await client.ok('GET', '/bookings/$id'))['address'], address);
    });

    test('закрепилась сама: мастеру нужно ехать, адрес виден', () async {
      final id = await book();
      now = now.add(const Duration(hours: 2));
      await closeOverdue(db, now);
      await expectShown(id);
    });

    test('без карты: ни точки, ни района', () async {
      final id = await book(onMap: false);
      await expectHidden(id);
      final accepted = await master.ok('POST', '/bookings/$id/accept');
      expect(accepted['address'], address);
      expect(accepted['point'], null);
    });

    test('посторонний не видит запись вообще', () async {
      final id = await book();
      await master.ok('POST', '/bookings/$id/accept');
      expect(await other.fail('GET', '/bookings/$id'), 'notFound');
      expect(await list(other, 'GET', '/bookings'), isEmpty);
    });
  });
}
