import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

void main() {
  late Pool<void> db;
  late TestClient app;

  const form = {
    'fullName': 'Шерзод Каримов',
    'trades': ['plumber', 'tiling'],
    'otherTrade': false,
    'experience': 'over9',
    'districts': 'Чиланзар, Юнусабад',
    'priceFrom': 150000,
  };
  const work = {
    'title': 'Душевая',
    'category': 'Ванные',
    'image': 'shower',
    'before': 'before',
    'morePhotos': ['sink'],
    'termHours': 120,
    'price': 9000000,
    'done': ['Положил плитку'],
  };

  setUpAll(() async => db = await openTestDatabase());
  tearDownAll(() => db.close());
  setUp(() async {
    await db.execute('TRUNCATE users, logins CASCADE');
    app = TestClient(
      createHandler(db, Config.load(overrides: {'DEV': 'true'})),
    );
  });

  test('без входа ничего своего нет', () async {
    for (final (method, path) in [
      ('GET', '/me'),
      ('PATCH', '/me'),
      ('PUT', '/me/master'),
      ('POST', '/me/works'),
    ]) {
      expect(await app.fail(method, path, {'role': 'master'}), 'unauthorized');
    }
    app.token = 'чужой';
    expect(await app.fail('GET', '/me'), 'unauthorized');
  });

  test('роль и имя', () async {
    await app.signIn('901234567', role: 'client');
    expect(
      (await app.ok('PATCH', '/me', {'role': 'master'}))['role'],
      'master',
    );
    final me = await app.ok('PATCH', '/me', {'name': ' Нигора '});
    expect(me['name'], 'Нигора');
    expect(me['role'], 'master');
    expect(await app.fail('PATCH', '/me', {'role': 'admin'}), 'badRequest');
    expect(await app.fail('PATCH', '/me', {'name': ' '}), 'badRequest');
  });

  test('анкета, работа, каталог', () async {
    await app.signIn('901234567', role: 'master');
    expect(await app.fail('POST', '/me/works', work), 'noMaster');

    var me = await app.ok('PUT', '/me/master', form);
    expect(me['name'], 'Шерзод Каримов');
    expect(me['master']['trades'], ['plumber', 'tiling']);
    expect(me['master']['rating'], isNull);
    expect(
      await catalog(app),
      isEmpty,
      reason: 'без работ в каталоге не виден',
    );

    me = await app.ok('POST', '/me/works', work);
    me = await app.ok('POST', '/me/works', {...work, 'title': 'Вторая'});
    final works = me['master']['works'] as List;
    expect([for (final work in works) work['title']], ['Вторая', 'Душевая']);
    expect(works.last['termHours'], 120);
    expect(works.last['done'], ['Положил плитку']);
    expect((await catalog(app)).single['id'], me['id']);

    // Правка анкеты работ не трогает.
    me = await app.ok('PUT', '/me/master', {...form, 'priceFrom': 200000});
    expect(me['master']['priceFrom'], 200000);
    expect(me['master']['works'], hasLength(2));
    // Стал клиентом: анкета и работы на месте.
    me = await app.ok('PATCH', '/me', {'role': 'client'});
    expect(me['master']['works'], hasLength(2));
  });

  test('чужие анкета и работы не меняются', () async {
    final first = await app.signIn('901234567', role: 'master');
    await app.ok('PUT', '/me/master', form);
    await app.ok('POST', '/me/works', work);

    final other = TestClient(app.handler);
    await other.signIn('901234568', role: 'master');
    final foreign = {'id': first['id'], 'masterId': first['id']};
    await other.ok('PUT', '/me/master', {
      ...form,
      ...foreign,
      'fullName': 'Другой',
    });
    await other.ok('POST', '/me/works', {...work, ...foreign});

    final me = await app.ok('GET', '/me');
    expect(me['master']['name'], 'Шерзод Каримов');
    expect(me['master']['works'], hasLength(1));
  });

  test('неправильные анкета и работа', () async {
    await app.signIn('901234567', role: 'master');
    for (final change in [
      {'fullName': ''},
      {'trades': <String>[]},
      {
        'trades': ['hacker'],
      },
      {'experience': 'много'},
      {'districts': 5},
      {'priceFrom': 0},
      {'priceFrom': 3000000000},
    ]) {
      final body = {...form, ...change};
      expect(await app.fail('PUT', '/me/master', body), 'badRequest');
    }
    // Профессии нет в списке, но есть «Другое».
    await app.ok('PUT', '/me/master', {
      ...form,
      'trades': <String>[],
      'otherTrade': true,
    });
    for (final change in [
      {'image': '../../secret'},
      {'before': 'нет'},
      {
        'morePhotos': ['нет'],
      },
      {'termHours': 0},
      {'price': -1},
      {'title': 'a\u0000b'},
    ]) {
      final body = {...work, ...change};
      expect(await app.fail('POST', '/me/works', body), 'badRequest');
    }
  });

  test('выход закрывает только это устройство', () async {
    await app.signIn('901234567');
    await db.execute('DELETE FROM logins');
    final phone = TestClient(app.handler);
    await phone.signIn('901234567');

    await app.ok('POST', '/auth/signout');
    expect(await app.fail('GET', '/me'), 'unauthorized');
    await phone.ok('GET', '/me');
  });
}

Future<List<dynamic>> catalog(TestClient app) async {
  final response = await app.handler(
    Request('GET', Uri.parse('http://localhost:8090/masters')),
  );
  return jsonDecode(await response.readAsString()) as List;
}
