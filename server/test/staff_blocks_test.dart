import 'package:test/test.dart';
import 'package:usta_server/db.dart';

import 'helpers.dart';
import 'staff_world.dart';

/// Блокировка из панели: запреты, записи и деньги.
void main() {
  final w = StaffWorld()..prepare();

  Map<String, Object?> block([int? days = 7]) => {
    'days': days,
    'reason': 'Грубость',
    'note': 'Жалоба 12',
  };
  Future<Row> put(int user, {TestClient? by, int? days = 7}) =>
      (by ?? w.admin).ok('POST', '/staff/users/$user/block', block(days));
  List<Object?> ids(Object? list) => [
    for (final row in list! as List) row['id'],
  ];

  /// Входит снова: прошлые ключи блокировка стёрла.
  Future<Row> enter(TestClient app, String phone) async {
    await w.db.execute('TRUNCATE logins');
    return app.signIn(phone);
  }

  group('запреты', () {
    test('ключи стёрты, после входа открыт только аккаунт', () async {
      await put(w.clientId);
      expect(await w.client.fail('GET', '/me'), 'unauthorized');
      final me = await enter(w.client, '901234561');
      expect(me['blocked']['reason'], 'Грубость');
      expect(await w.client.fail('GET', '/bookings'), 'blocked');
    });

    test('заблокированному не написать, не позвонить, не заказать', () async {
      final order = {
        'masterId': w.masterId,
        'task': 'Кран',
        'address': 'Чиланзар',
        'day': '2027-01-05',
        'hour': 9,
      };
      await w.client.ok('POST', '/chats/master/${w.masterId}/messages', {
        'key': 'a',
        'text': 'Здравствуйте',
      });
      await put(w.masterId);
      for (final (path, body) in [
        ('/chats/master/${w.masterId}/messages', {'key': 'b', 'text': 'Ау'}),
        ('/calls', {'peer': 'master', 'id': w.masterId, 'device': 'окно'}),
        ('/bookings', order),
      ]) {
        expect(
          await w.client.fail('POST', path, body),
          'personBlocked',
          reason: path,
        );
      }
      // Прежнюю переписку видно, повтор уже отправленного не ошибка.
      final chat = await w.client.ok(
        'GET',
        '/chats/master/${w.masterId}/messages',
      );
      expect(chat['items'], hasLength(1));
      await w.client.ok('POST', '/chats/master/${w.masterId}/messages', {
        'key': 'a',
        'text': 'Здравствуйте',
      });
      // И заблокированный клиент для мастера тоже недоступен.
      await w.admin.ok('POST', '/staff/users/${w.masterId}/unblock', {
        'reason': 'Ошибка',
      });
      await enter(w.master, '901234563');
      await put(w.clientId);
      expect(
        await w.master.fail('POST', '/chats/client/${w.clientId}/messages', {
          'key': 'c',
          'text': 'Ау',
        }),
        'personBlocked',
      );
    });

    test('мастера нет в каталоге, на странице пауза, окон нет', () async {
      Future<int> shown() async => (await w.db.rows(
        'SELECT 1 AS yes FROM masters WHERE id = @id '
        'AND current_block(id, @now::timestamptz) IS NULL',
        {'id': w.masterId, 'now': w.now},
      )).length;
      expect(await shown(), 1);
      await put(w.masterId);
      expect(await shown(), 0);
      final page = await w.client.ok('GET', '/masters/${w.masterId}');
      expect((page['paused'], page['freeThisWeek']), (true, false));
      expect('$page', isNot(contains('Грубость')));
      final slots = await w.client.ok('GET', '/masters/${w.masterId}/slots');
      expect(slots['days'], isEmpty);
      expect(slots['pausedUntil'], isNull);
      w.now = at(12, 10);
      final after = await w.client.ok('GET', '/masters/${w.masterId}');
      expect(after['paused'], false);
    });
  });

  group('записи', () {
    test('без ответа и ближние отменяются без последствий', () async {
      final waiting = await w.book(hour: 15);
      final soon = await w.withTravel();
      final later = await w.accepted(by: w.other, day: 20);
      expect(w.bank.balance, 50000);
      final plan = await w.admin.ok(
        'GET',
        '/staff/users/${w.masterId}/block-preview?days=7',
      );
      expect(ids(plan['cancelled']), [waiting, soon]);
      expect(ids(plan['kept']), [later]);
      // Просмотр ничего не меняет.
      expect(await w.status(soon), 'accepted');

      expect(await put(w.masterId), plan);
      expect(await w.status(waiting), 'cancelled');
      expect(await w.status(soon), 'cancelled');
      expect(await w.status(later), 'accepted');
      expect((await w.payment(soon, 'travel'))['status'], 'refunded');
      expect(w.bank.balance, 0);
      final seen = await w.client.ok('GET', '/bookings/$soon');
      expect(seen['closedReason'], 'service');
      for (final table in ['client_events', 'rating_events']) {
        expect(await w.db.rows('SELECT * FROM $table'), isEmpty);
      }
      final answers = await w.db.rows(
        'SELECT kind FROM reliability_answers(@now::timestamptz, @id) '
        "WHERE kind <> 'answered'",
        {'now': w.now, 'id': w.masterId},
      );
      expect(answers, isEmpty);
      // Время снова свободно.
      expect(
        await w.db.rows('SELECT * FROM busy_times WHERE booking_id = @id', {
          'id': soon,
        }),
        isEmpty,
      );
    });

    test('бессрочно: отменяются и дальние', () async {
      final later = await w.accepted(day: 20);
      await put(w.clientId, days: null);
      expect(await w.status(later), 'cancelled');
    });

    test('окно уже началось: решает сотрудник', () async {
      final id = await w.withTravel();
      w.now = at(5, 10);
      final plan = await put(w.clientId);
      expect(ids(plan['needHands']), [id]);
      expect(await w.status(id), 'accepted');
      expect((await w.payment(id, 'travel'))['status'], 'paid');
    });

    test('клиент заплатил и не принял: деньги ждут решения', () async {
      final id = await w.paidWork();
      final plan = await put(w.clientId);
      expect(ids(plan['frozen']), [id]);
      expect((await w.payment(id))['status'], 'disputed');
      // Сами мастеру не уйдут, сколько ни жди.
      w.now = at(30, 10);
      await w.master.ok('GET', '/bookings/$id');
      expect((await w.payment(id))['status'], 'disputed');
      expect(w.bank.balance, 950000);
    });

    test('закончена, но не принята: то же', () async {
      final id = await w.paidWork();
      await w.act(w.master, id, 'finish');
      expect(ids((await put(w.clientId))['frozen']), [id]);
      expect(w.bank.balance, 950000);
    });

    test('заблокирован мастер: клиент принимает сам', () async {
      final id = await w.paidWork();
      final plan = await put(w.masterId);
      expect(ids(plan['kept']), [id]);
      await w.act(w.client, id, 'finish');
      expect((await w.payment(id))['status'], 'released');
    });

    test('деньги в пути: пришли и сразу вернулись', () async {
      await w.master.ok('PUT', '/me/zones', {
        'zones': [
          {'lat': 41.6, 'lng': 69.6, 'radiusKm': 1},
        ],
        'nearKm': 0,
      });
      final id = await w.book();
      await w.act(w.master, id, 'offer', {'price': 50000});
      w.bank.loseAnswer = true;
      await w.act(w.client, id, 'accept', {'price': 50000});
      await put(w.masterId);
      expect(await w.status(id), 'cancelled');
      w.bank.loseAnswer = false;
      w.now = w.now.add(const Duration(minutes: 2));
      await w.payments.settle(w.db);
      w.now = w.now.add(const Duration(minutes: 2));
      await w.payments.settle(w.db);
      expect((await w.payment(id, 'travel'))['status'], 'refunded');
      expect(w.bank.balance, 0);
    });

    test('заявка и блокировка одновременно: заявка не остаётся', () async {
      for (var i = 0; i < 5; i++) {
        await Future.wait([
          w.other.send('POST', '/bookings', {
            'masterId': w.masterId,
            'task': 'Кран',
            'address': 'Чиланзар',
            'day': '2027-01-05',
            'hour': 9,
          }),
          put(w.masterId),
        ]);
        final open = await w.db.rows(
          "SELECT id FROM bookings WHERE status <> 'cancelled'",
        );
        expect(open, isEmpty);
        await w.admin.ok('POST', '/staff/users/${w.masterId}/unblock', {
          'reason': 'Проверка',
        });
      }
    });
  });

  group('права', () {
    test('модератору: срок до предела, бессрочно только админ', () async {
      final path = '/staff/users/${w.clientId}/block';
      expect(await w.moderator.fail('POST', path, block(31)), 'blockLimit');
      expect(await w.moderator.fail('POST', path, block(null)), 'blockLimit');
      await w.moderator.ok('POST', path, block(30));
    });

    test('блокировку админа модератор не меняет и не снимает', () async {
      await put(w.clientId);
      final path = '/staff/users/${w.clientId}';
      expect(
        await w.moderator.fail('POST', '$path/unblock', {'reason': 'Ошибка'}),
        'blockByAdmin',
      );
      expect(
        await w.moderator.fail('POST', '$path/block', block(1)),
        'blockByAdmin',
      );
      await w.admin.ok('POST', '$path/unblock', {'reason': 'Ошибка'});
      // Второй раз снимать нечего, и в журнале это одна строка.
      await w.admin.ok('POST', '$path/unblock', {'reason': 'Ошибка'});
      expect(await w.log('user.unblock'), hasLength(1));
      await put(w.clientId, by: w.moderator);
      await w.moderator.ok('POST', '$path/unblock', {'reason': 'Ошибка'});
    });

    test('себя и сотрудника нельзя, остальным закрыто', () async {
      expect(
        await w.admin.fail('POST', '/staff/users/${w.adminId}/block', block()),
        'ownCase',
      );
      expect(
        await w.admin.fail(
          'POST',
          '/staff/users/${w.moderatorId}/block',
          block(),
        ),
        'isStaff',
      );
      for (final (method, path) in [
        ('GET', '/staff/users/${w.clientId}/block-preview'),
        ('POST', '/staff/users/${w.clientId}/block'),
        ('POST', '/staff/users/${w.clientId}/unblock'),
      ]) {
        expect(
          await w.master.fail(method, path, method == 'GET' ? null : block()),
          'staffOnly',
        );
      }
      expect(
        await w.admin.fail('POST', '/staff/users/999999/block', block()),
        'notFound',
      );
      expect(
        await w.admin.fail('POST', '/staff/users/${w.clientId}/block', {
          'days': 3,
        }),
        'reasonRequired',
      );
    });

    test('новая заменяет старую, обе в истории и в журнале', () async {
      await put(w.clientId, by: w.moderator, days: 3);
      await put(w.clientId, days: null);
      final rows = await w.db.rows(
        'SELECT ends_at, lifted_at FROM user_blocks ORDER BY id',
      );
      expect(rows, hasLength(2));
      expect(rows.first['lifted_at'], isNotNull);
      expect((rows.last['ends_at'], rows.last['lifted_at']), (null, null));
      final log = (await w.log('user.block')).last;
      expect(log['before'], {'until': at(7, 10).toIso8601String()});
      expect(log['after']['until'], isNull);
      expect(log['reason'], 'Грубость');
    });
  });
}
