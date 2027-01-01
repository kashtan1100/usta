import 'package:test/test.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/staff.dart';
import 'package:usta_server/staff_people.dart';

import 'helpers.dart';
import 'staff_world.dart';

/// Поиск, карточки людей и заказов, личное по просьбе.
void main() {
  final w = StaffWorld()..prepare();

  List<Object?> ids(Row answer) => [
    for (final row in answer['items'] as List) row['id'],
  ];
  Future<List<Object?>> users(String query) async =>
      ids(await w.moderator.ok('GET', '/staff/users?$query'));
  Future<List<Object?>> bookings(String query) async =>
      ids(await w.moderator.ok('GET', '/staff/bookings?$query'));

  group('люди', () {
    test('поиск по имени, номеру и телефону целиком', () async {
      await w.client.ok('PATCH', '/me', {'name': 'Лола 100%'});
      expect(await users('q=лола'), [w.clientId]);
      expect(await users('q=100%25'), [w.clientId]);
      // Знак шаблона это просто буква.
      expect(await users('q=%25лола'), isEmpty);
      expect(await users('q=Каримов'), [w.masterId]);
      expect(await users('q=${w.clientId}'), [w.clientId]);
      expect(await users('q=901234561'), [w.clientId]);
      expect(
        await users('q=${Uri.encodeQueryComponent('+998 (90) 123-45-61')}'),
        [w.clientId],
      );
      expect(await users('q=90123456'), isEmpty);
      expect(await users('role=master'), [w.masterId]);
      expect(await users('role=staff'), [w.moderatorId, w.adminId]);
      expect(await users('blocked=true'), isEmpty);
      await addBlock(w.db, w.clientId, from: w.now);
      expect(await users('blocked=true'), [w.clientId]);
    });

    test('список по страницам', () async {
      for (var i = 0; i < 25; i++) {
        await addUser(w.db);
      }
      final first = await w.admin.ok('GET', '/staff/users?q=Тест');
      expect(first['items'], hasLength(20));
      final rest = await w.admin.ok(
        'GET',
        '/staff/users?q=Тест&before=${first['next']}',
      );
      expect((ids(rest).length, rest['next']), (5, null));
      expect({...ids(first), ...ids(rest)}, hasLength(25));
    });

    test('карточка: телефон скрыт, работы и журнал на месте', () async {
      await w.released();
      final card = await w.moderator.ok('GET', '/staff/users/${w.masterId}');
      expect(card['logins'], [
        {'provider': 'phone', 'display': '•••••••63'},
      ]);
      expect('$card', isNot(contains('1234563')));
      expect(card['master']['fullName'], 'Шерзод Каримов');
      expect(card['master']['works'].single['hidden'], false);
      expect((card['counts']['asMaster'], card['counts']['asClient']), (1, 0));
      expect(card['blocked'], isNull);
      expect(card['blocks'], isEmpty);
      final client = await w.moderator.ok('GET', '/staff/users/${w.clientId}');
      expect(client['master'], isNull);
      expect(
        await w.moderator.fail('GET', '/staff/users/${w.moderatorId}'),
        'ownCase',
      );
      expect(await w.admin.fail('GET', '/staff/users/999999'), 'notFound');
    });

    test('блокировка в карточке: действующая и прошлые', () async {
      final path = '/staff/users/${w.clientId}';
      await w.admin.ok('POST', '$path/block', {'days': 3, 'reason': 'Первая'});
      await w.admin.ok('POST', '$path/block', {'days': 9, 'reason': 'Вторая'});
      final card = await w.moderator.ok('GET', path);
      expect(card['blocked']['reason'], 'Вторая');
      expect(card['blocked']['by']['id'], w.adminId);
      expect(card['blocks'].single['reason'], 'Первая');
      expect(card['log'], hasLength(2));
    });

    test('чужие входы не показываем целиком', () {
      expect(maskLogin('phone', '90 123 45 67'), '•••••••67');
      expect(maskLogin('google', 'aziz@example.com'), 'a•••');
      expect(maskLogin('telegram', '@aziz'), 'a•••');
      expect(maskLogin('telegram', ''), '•••');
    });

    test('имя и аватар, обратно тоже', () async {
      final path = '/staff/users/${w.clientId}';
      await w.client.ok('PUT', '/me/avatar', {'preset': 'cat'});
      var card = await w.moderator.ok('PATCH', path, {
        'name': 'Лола',
        'reason': 'Оскорбление в имени',
      });
      expect(card['name'], 'Лола');
      final hide = {'hidden': true, 'reason': 'Неприлично'};
      card = await w.moderator.ok('POST', '$path/avatar', hide);
      expect((card['avatar'], card['avatarHidden']), (null, true));
      await w.moderator.ok('POST', '$path/avatar', hide);
      expect(await w.log('user.avatar'), hasLength(1));
      final show = {'hidden': false, 'reason': 'Ошиблись'};
      card = await w.moderator.ok('POST', '$path/avatar', show);
      expect((card['avatar'], card['avatarHidden']), ('preset/cat', false));
      await w.moderator.ok('POST', '$path/avatar', hide);
      await w.client.ok('PUT', '/me/avatar', {'preset': 'bird'});
      expect(
        await w.moderator.fail('POST', '$path/avatar', show),
        'avatarChanged',
      );
    });
  });

  group('заказы', () {
    test('вся история, но без кода, адреса и телефонов', () async {
      final id = await w.released();
      await w.act(w.client, id, 'review', {'stars': 5, 'text': 'Отлично'});
      final row = await w.db.row(
        'SELECT arrival_code FROM bookings WHERE id = @id',
        {'id': id},
      );
      for (final app in [w.moderator, w.admin]) {
        final card = await app.ok('GET', '/staff/bookings/$id');
        expect(card['client']['id'], w.clientId);
        expect(card['master']['name'], 'Шерзод Каримов');
        expect(card['estimates'], hasLength(1));
        expect(card['review']['hidden'], false);
        expect(card['events'], isNotEmpty);
        expect(card['payments'].single['feeBps'], isA<int>());
        expect(card['payments'].single['canRefund'], {
          'labor': 800000,
          'materials': 150000,
        });
        expect(card['ratingEvents'], isNotEmpty);
        expect(card['refundLeft'], app == w.admin ? null : 1000000);
        final list = await app.ok('GET', '/staff/bookings');
        for (final text in ['$card', '$list']) {
          expect(text, isNot(contains('дом 12')));
          expect(text, isNot(contains('41.2756')));
          expect(text, isNot(contains('12345')));
          expect(text.toLowerCase(), isNot(contains('arrivalcode')));
          expect(RegExp('\\b${row!['arrival_code']}\\b').hasMatch(text), false);
        }
      }
    });

    test('поиск по номеру, человеку, статусу и страницами', () async {
      final a = await w.accepted();
      final b = await w.book(by: w.other, day: 6);
      expect(await bookings(''), [b, a]);
      expect(await bookings('q=$a'), [a]);
      expect(await bookings('userId=${w.otherId}'), [b]);
      expect(await bookings('userId=${w.masterId}'), [b, a]);
      expect(await bookings('status=pending'), [b]);
      expect(await bookings('before=$b'), [a]);
      expect(
        await w.moderator.fail('GET', '/staff/bookings?issue=other'),
        'badRequest',
      );
    });

    test('что ждёт сотрудника: сводка и списки', () async {
      Future<Row> summary() => w.moderator.ok('GET', '/staff/summary');
      expect(await summary(), {
        'noShows': 0, 'workProblems': 0, 'needHands': 0, //
        'stuckPayments': 0, 'blocked': 0, 'newTickets': 0, 'myUnread': 0,
      });
      await w.other.ok('POST', '/support/tickets', {
        'key': 'summary',
        'side': 'client',
        'topic': 'app',
        'text': 'Не открывается',
      });
      expect((await summary())['newTickets'], 1);
      final started = await w.accepted();
      final paid = await w.paidWork(day: 6);
      await w.act(w.client, paid, 'work-problem', {'reason': 'Течёт'});
      w.bank.refundsBroken = true;
      await w.admin.ok('POST', '/staff/bookings/$paid/resolve-work', {
        'laborBack': 1000,
        'materialsBack': 0,
        'total': 950000,
        'reason': 'Часть',
      });
      await addBlock(w.db, w.masterId, from: w.now);
      // `refunds` пишет время базы, а часы здесь свои.
      await w.db.execute("UPDATE refunds SET created_at = '2027-01-01'");
      expect(await bookings('issue=needHands'), [started]);
      expect(await bookings('issue=stuckPayment'), [paid]);
      expect(await bookings('issue=workProblem'), isEmpty);
      final found = await summary();
      expect(
        (found['needHands'], found['stuckPayments'], found['blocked']),
        (1, 1, 1),
      );
    });

    test('свой заказ в списке без задачи, открыть нельзя', () async {
      final id = await w.accepted();
      await addStaff(w.db, w.clientId, StaffRole.moderator);
      final row = (await w.client.ok('GET', '/staff/bookings'))['items'][0];
      expect((row['own'], row['task']), (true, ''));
      expect(row['issues'], isEmpty);
      for (final name in ['address', 'messages', 'reliability']) {
        expect(
          await w.client.fail('POST', '/staff/bookings/$id/$name', {
            'reason': 'Хочу',
            'counted': false,
          }),
          'ownCase',
        );
      }
    });

    test('отказ не считать и снова считать', () async {
      final id = await w.book();
      await w.act(w.master, id, 'decline');
      Future<int> points() async => (await w.db.row(
        'SELECT points::int AS points '
        'FROM master_reliability(@now::timestamptz, @id)',
        {'now': w.now, 'id': w.masterId},
      ))!['points'];
      final before = await points();
      expect(before, greaterThan(0));
      final path = '/staff/bookings/$id/reliability';
      final off = {'counted': false, 'reason': 'Заболел, есть справка'};
      final card = await w.moderator.ok('POST', path, off);
      expect(card['reliabilityCounted'], false);
      expect(await points(), 0);
      await w.moderator.ok('POST', path, off);
      expect(await w.log('booking.reliability'), hasLength(1));
      await w.moderator.ok('POST', path, {...off, 'counted': true});
      expect(await points(), before);
    });
  });

  group('личное по просьбе', () {
    test('телефон и адрес: с причиной и в журнал, сами туда не идут', () async {
      final id = await w.accepted();
      final contacts = '/staff/users/${w.clientId}/contacts';
      final address = '/staff/bookings/$id/address';
      const why = {'reason': 'Клиент не отвечает'};
      expect(await w.moderator.fail('POST', contacts, {}), 'reasonRequired');
      final shown = await w.moderator.ok('POST', contacts, why);
      expect('${shown['identities']}', contains('61'));
      expect('${shown['identities']}', isNot(contains('•')));
      final place = await w.moderator.ok('POST', address, why);
      expect(place['address'], 'Чиланзар, дом 12');
      expect(place['point']['lat'], 41.2756);
      final log = [
        ...await w.log('user.contacts'),
        ...await w.log('booking.address'),
      ];
      expect(log, hasLength(2));
      expect('$log', isNot(contains('дом 12')));
      expect('$log', isNot(contains('41.27')));
      expect('$log', isNot(contains('12345')));
    });

    test('предел за сутки, повтор за час не считается', () async {
      await w.db.execute(
        'UPDATE settings SET value = 2 '
        "WHERE key = 'moderator_views_per_day'",
      );
      addTearDown(
        () => w.db.execute(
          'UPDATE settings SET value = 50 '
          "WHERE key = 'moderator_views_per_day'",
        ),
      );
      Future<(int, Map<String, dynamic>)> open(TestClient app, int user) => app
          .send('POST', '/staff/users/$user/contacts', {'reason': 'Проверка'});
      final all = await Future.wait([
        for (final user in [w.clientId, w.otherId, w.masterId])
          open(w.moderator, user),
      ]);
      expect(all.map((a) => a.$1), unorderedEquals([200, 200, 409]));
      expect(all.singleWhere((a) => a.$1 == 409).$2['error'], 'viewsLimit');
      // Уже открытое открыть можно.
      final opened = (await w.log('user.contacts')).first['target_id'] as int;
      expect((await open(w.moderator, opened)).$1, 200);
      final me = await w.moderator.ok('GET', '/staff/me');
      expect((me['limits']['viewsLeft'], me['limits']['viewsPerDay']), (0, 2));
      expect((await w.admin.ok('GET', '/staff/me'))['limits'], isNull);
      for (final user in [w.clientId, w.otherId, w.masterId]) {
        expect((await open(w.admin, user)).$1, 200);
      }
      w.now = w.now.add(const Duration(hours: 25));
      expect((await open(w.moderator, w.masterId)).$1, 200);
    });

    test('переписка только по спору, прочитанной не становится', () async {
      final id = await w.paidWork();
      final chat = '/chats/master/${w.masterId}/messages';
      await w.client.ok('POST', chat, {'key': 'a', 'text': 'Вы где?'});
      await w.master.ok('POST', '/chats/client/${w.clientId}/messages', {
        'key': 'b',
        'text': 'Еду',
      });
      final path = '/staff/bookings/$id/messages';
      const why = {'reason': 'Разбираю спор'};
      expect(await w.moderator.fail('POST', path, why), 'noCase');
      expect((await w.admin.ok('POST', path, why))['items'], hasLength(2));
      await w.act(w.client, id, 'work-problem', {'reason': 'Течёт'});
      final items =
          (await w.moderator.ok('POST', path, why))['items'] as List<dynamic>;
      expect(
        [for (final row in items) (row['side'], row['text'])],
        [('client', 'Вы где?'), ('master', 'Еду')],
      );
      expect((await w.client.ok('GET', '/chats'))['unread']['client'], 1);
      expect('${await w.log('booking.messages')}', isNot(contains('Еду')));
    });
  });

  test('заметки к человеку и заказу', () async {
    final id = await w.accepted();
    for (final (target, number) in [('user', w.clientId), ('booking', id)]) {
      await w.moderator.ok('POST', '/staff/notes', {
        'target': target,
        'id': number,
        'text': 'Звонил, просит подождать',
      });
    }
    final user = await w.admin.ok('GET', '/staff/users/${w.clientId}');
    final booking = await w.admin.ok('GET', '/staff/bookings/$id');
    for (final card in [user, booking]) {
      final note = card['log'].single;
      expect(note['reason'], 'Звонил, просит подождать');
      expect(note['by']['id'], w.moderatorId);
    }
    expect(
      await w.moderator.fail('POST', '/staff/notes', {
        'target': 'user',
        'id': 999999,
        'text': 'Кто это',
      }),
      'notFound',
    );
  });

  test('клиенту и мастеру всё это закрыто', () async {
    final id = await w.accepted();
    for (final path in [
      '/staff/me', '/staff/summary', '/staff/users', '/staff/bookings', //
      '/staff/users/${w.otherId}', '/staff/bookings/$id',
    ]) {
      expect(await w.client.fail('GET', path), 'staffOnly', reason: path);
    }
    const body = {'reason': 'Хочу', 'counted': false, 'hidden': true};
    for (final path in [
      '/staff/notes', '/staff/users/${w.otherId}/contacts', //
      '/staff/users/${w.otherId}/avatar', '/staff/bookings/$id/address',
      '/staff/bookings/$id/messages', '/staff/bookings/$id/reliability',
    ]) {
      expect(await w.master.fail('POST', path, body), 'staffOnly');
    }
    expect(
      await w.master.fail('PATCH', '/staff/users/${w.otherId}', body),
      'staffOnly',
    );
    w.master.token = null;
    expect(await w.master.fail('GET', '/staff/users'), 'unauthorized');
  });
}
