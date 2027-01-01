import 'package:test/test.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/deadlines.dart';
import 'package:usta_server/staff.dart';

import 'helpers.dart';
import 'staff_world.dart';

/// Споры, возвраты, отмена заказа и остановка денег сотрудником.
void main() {
  final w = StaffWorld()..prepare();

  Map<String, Object?> back(String key, int labor, int materials, int left) => {
    'key': key,
    'labor': labor,
    'materials': materials,
    'left': left,
    'reason': 'Жалоба клиента',
  };
  Future<Row> only(Row card, [String kind = 'work']) async =>
      (card['payments'] as List).cast<Row>().singleWhere(
        (payment) => payment['kind'] == kind,
      );
  Future<String> refundPath(int booking, [String kind = 'work']) async =>
      '/staff/payments/${(await w.payment(booking, kind))['id']}/refund';
  Future<void> limits(int booking, int day) async {
    await w.db.execute(
      "UPDATE settings SET value = $booking WHERE key = 'moderator_refund_max'",
    );
    await w.db.execute(
      'UPDATE settings SET value = $day '
      "WHERE key = 'moderator_refund_day_max'",
    );
  }

  tearDown(() => limits(1000000, 5000000));

  /// Мастера не было, он спорит, деньги за проезд ждут.
  Future<int> noShow() async {
    final id = await w.withTravel();
    w.now = at(5, 13);
    await w.act(w.client, id, 'no-show');
    await w.act(w.master, id, 'dispute', {'reason': 'Я приехал'});
    expect((await w.payment(id, 'travel'))['status'], 'disputed');
    return id;
  }

  Future<int> problem() async {
    final id = await w.paidWork();
    await w.act(w.master, id, 'finish');
    await w.act(w.client, id, 'work-problem', {'reason': 'Течёт'});
    return id;
  }

  group('возврат', () {
    test('часть, потом ещё часть, потом весь остаток', () async {
      final id = await w.released();
      final path = await refundPath(id);
      var card = await w.admin.ok('POST', path, back('a', 100000, 0, 950000));
      var payment = await only(card);
      expect(payment['status'], 'released');
      expect(payment['canRefund'], {'labor': 700000, 'materials': 150000});
      // Комиссия осталась только с того, что у мастера.
      expect(payment['fee'], 7000);
      expect(w.bank.balance, 850000);

      await w.admin.ok('POST', path, back('b', 200000, 150000, 850000));
      expect(w.bank.balance, 500000);
      var sum = (await w.master.ok('GET', '/me/earnings'))['earned'];
      expect((sum['labor'], sum['materials'], sum['fee']), (500000, 0, 5000));
      expect(sum['payout'], 495000);

      card = await w.admin.ok('POST', path, back('c', 500000, 0, 500000));
      payment = await only(card);
      expect(payment['status'], 'refunded');
      expect(payment['canRefund'], isNull);
      expect(
        (payment['returnedLabor'], payment['returnedMaterials']),
        (800000, 150000),
      );
      // Провайдеру ушёл только остаток, всего ровно столько, сколько платили.
      expect(w.bank.balance, 0);
      expect(w.bank.refunded.values, unorderedEquals([100000, 350000, 500000]));
      sum = (await w.master.ok('GET', '/me/earnings'))['earned'];
      expect((sum['payout'], sum['fee']), (0, 0));
      expect(await w.log('payment.refund'), hasLength(3));
      expect(card['decisions'], hasLength(3));
      expect(
        await w.admin.fail('POST', path, back('d', 1, 0, 0)),
        'refundNotReady',
      );
    });

    test('весь сразу', () async {
      final id = await w.released();
      await w.admin.ok(
        'POST',
        await refundPath(id),
        back('a', 800000, 150000, 950000),
      );
      expect(w.bank.balance, 0);
      final seen = await w.client.ok('GET', '/bookings/$id');
      expect(seen['bill']['payment']['status'], 'refunded');
    });

    test('повтор с тем же номером второй раз не возвращает', () async {
      final path = await refundPath(await w.released());
      final body = back('a', 100000, 0, 950000);
      final first = await w.admin.ok('POST', path, body);
      final second = await w.admin.ok('POST', path, body);
      expect(second['payments'], first['payments']);
      expect(w.bank.balance, 850000);
      expect(await w.log('payment.refund'), hasLength(1));
      expect(
        await w.admin.fail('POST', path, back('a', 200000, 0, 950000)),
        'keyUsed',
      );
      // Чужой номер тоже занят, даже с той же суммой.
      expect(await w.moderator.fail('POST', path, body), 'keyUsed');
    });

    test('один и тот же десять раз сразу: возвращаем один', () async {
      final path = await refundPath(await w.released());
      final body = back('a', 300000, 0, 950000);
      final all = await Future.wait([
        for (var i = 0; i < 10; i++) w.admin.send('POST', path, body),
      ]);
      expect(all.map((answer) => answer.$1), everyElement(200));
      expect(w.bank.balance, 650000);
      expect(await w.log('payment.refund'), hasLength(1));
    });

    test('двое сразу: второй видит, что сумма изменилась', () async {
      final path = await refundPath(await w.released());
      final all = await Future.wait([
        w.admin.send('POST', path, back('a', 600000, 0, 950000)),
        w.moderator.send('POST', path, back('b', 600000, 0, 950000)),
      ]);
      expect(all.map((answer) => answer.$1), unorderedEquals([200, 409]));
      final refused = all.singleWhere((answer) => answer.$1 == 409).$2;
      expect((refused['error'], refused['left']), ('refundChanged', 350000));
      expect(w.bank.balance, 350000);
    });

    test('больше, чем осталось за работу или материалы, нельзя', () async {
      final path = await refundPath(await w.released());
      final (status, body) = await w.admin.send(
        'POST',
        path,
        back('a', 0, 150001, 950000),
      );
      expect(status, 409);
      expect(body['error'], 'refundTooMuch');
      expect((body['labor'], body['materials']), (800000, 150000));
      expect(
        await w.admin.fail('POST', path, back('a', 800001, 0, 950000)),
        'refundTooMuch',
      );
      expect(
        await w.admin.fail('POST', path, back('a', 0, 0, 950000)),
        'badRequest',
      );
      expect(
        await w.admin.fail('POST', path, back('a', -1, 0, 950000)),
        'badRequest',
      );
      expect(w.bank.balance, 950000);
      // И в обход сервера база больше не отдаст.
      final id = path.split('/')[3];
      await expectLater(
        w.db.rows("SELECT refund_payment($id, 800001, 0, now())::text"),
        throwsA(isA<Object>()),
      );
    });

    test('деньги ещё не у мастера: рано', () async {
      final id = await w.paidWork();
      expect(
        await w.admin.fail(
          'POST',
          await refundPath(id),
          back('a', 1000, 0, 950000),
        ),
        'refundNotReady',
      );
    });

    test('за проезд тоже можно', () async {
      final id = await w.withTravel();
      await w.arrive(id);
      final path = await refundPath(id, 'travel');
      await w.admin.ok('POST', path, back('a', 20000, 0, 50000));
      expect(w.bank.balance, 30000);
      final sum = (await w.master.ok('GET', '/me/earnings'))['earned'];
      expect((sum['travel'], sum['amount']), (30000, 30000));
      final seen = await w.master.ok('GET', '/bookings/$id');
      expect(
        seen['travel']['payment'],
        allOf(containsPair('returned', 20000), containsPair('fee', 300)),
      );
    });

    test('провайдер упал посреди возврата: доделаем один раз', () async {
      final id = await w.released();
      final path = await refundPath(id);
      w.bank.refundsBroken = true;
      var card = await w.admin.ok('POST', path, back('a', 100000, 0, 950000));
      expect((await only(card))['refunds'][0]['status'], 'refunding');
      card = await w.admin.ok('POST', path, back('b', 700000, 150000, 850000));
      expect((await only(card))['status'], 'refunding');
      expect(w.bank.balance, 950000);
      // Провайдер ожил. Раньше чем через минуту не спрашиваем.
      w.bank.refundsBroken = false;
      await w.payments.settle(w.db);
      expect(w.bank.balance, 950000);
      w.now = w.now.add(const Duration(minutes: 2));
      await Future.wait([for (var i = 0; i < 5; i++) w.payments.settle(w.db)]);
      expect(w.bank.balance, 0);
      expect(w.bank.refunded, hasLength(2));
      card = await w.admin.ok('GET', '/staff/bookings/$id');
      expect((await only(card))['status'], 'refunded');
      expect((await only(card))['refunds'][0]['status'], 'refunded');
    });

    test('деньги ушли, а ответ потерялся: второй раз не уйдут', () async {
      final id = await w.released();
      final path = await refundPath(id);
      await w.admin.ok('POST', path, back('a', 100000, 0, 950000));
      // Сервер упал, не успев записать, что вернул.
      await w.db.execute(
        "UPDATE refunds SET status = 'refunding', settled_at = NULL",
      );
      w.now = w.now.add(const Duration(minutes: 2));
      await w.payments.settle(w.db);
      expect(w.bank.refunded, hasLength(1));
      expect(w.bank.balance, 850000);
    });

    test('не записалось в журнал: денег не вернули', () async {
      final id = await w.released();
      final path = await refundPath(id);
      await w.db.execute(
        'CREATE FUNCTION break_log() RETURNS trigger LANGUAGE plpgsql AS '
        r"$$ BEGIN RAISE EXCEPTION 'обрыв'; END $$",
      );
      await w.db.execute(
        'CREATE TRIGGER break_log BEFORE INSERT ON staff_log '
        'FOR EACH ROW EXECUTE FUNCTION break_log()',
      );
      try {
        final (status, _) = await w.admin.send(
          'POST',
          path,
          back('a', 100000, 0, 950000),
        );
        expect(status, 500);
      } finally {
        await w.db.execute('DROP TRIGGER break_log ON staff_log');
        await w.db.execute('DROP FUNCTION break_log()');
      }
      expect((await w.payment(id))['back_labor'], 0);
      expect(await w.db.rows('SELECT * FROM staff_refunds'), isEmpty);
      await w.payments.settle(w.db);
      expect(w.bank.balance, 950000);
      // И тот же номер потом проходит.
      await w.admin.ok('POST', path, back('a', 100000, 0, 950000));
      expect(w.bank.balance, 850000);
    });

    test('плохой отзыв от полного возврата не тяжелеет', () async {
      final id = await w.released();
      await w.act(w.client, id, 'review', {'stars': 1});
      Future<double> weight() async => double.parse(
        '${(await w.db.row("SELECT weight FROM rating_votes WHERE booking_id = $id AND kind = 'review'"))!['weight']}',
      );
      final before = await weight();
      await w.admin.ok(
        'POST',
        await refundPath(id),
        back('a', 800000, 150000, 950000),
      );
      expect(await weight(), lessThan(before));
      expect(await weight(), greaterThan(0));
    });
  });

  group('предел модератора', () {
    test('по частям больше предела не вернуть', () async {
      await limits(300000, 5000000);
      final id = await w.released();
      final path = await refundPath(id);
      await w.moderator.ok('POST', path, back('a', 200000, 0, 950000));
      final (status, body) = await w.moderator.send(
        'POST',
        path,
        back('b', 100001, 0, 750000),
      );
      expect(
        (status, body['error'], body['max']),
        (409, 'refundLimit', 100000),
      );
      // Второй модератор тот же заказ не добавит.
      await addStaff(w.db, w.otherId, StaffRole.moderator);
      expect(
        await w.other.fail('POST', path, back('c', 100001, 0, 750000)),
        'refundLimit',
      );
      await w.other.ok('POST', path, back('d', 100000, 0, 750000));
      expect(w.bank.balance, 650000);
      // Админу можно.
      await w.admin.ok('POST', path, back('e', 500000, 150000, 650000));
      expect(w.bank.balance, 0);
    });

    test('части одновременно тоже', () async {
      await limits(300000, 5000000);
      final path = await refundPath(await w.released());
      await addStaff(w.db, w.otherId, StaffRole.moderator);
      // Сумму на экране угадали оба: держит именно предел.
      await Future.wait([
        for (final (i, app) in [w.moderator, w.other].indexed)
          for (final left in [950000, 750000, 550000])
            app.send('POST', path, back('$i-$left', 200000, 0, left)),
      ]);
      expect(w.bank.balance, 750000);
    });

    test('за сутки по разным заказам', () async {
      await limits(1000000, 300000);
      final first = await w.released();
      final second = await w.released(day: 6);
      await w.moderator.ok(
        'POST',
        await refundPath(first),
        back('a', 200000, 0, 950000),
      );
      final path = await refundPath(second);
      final all = await Future.wait([
        w.moderator.send('POST', path, back('b', 100000, 0, 950000)),
        w.moderator.send('POST', path, back('c', 100001, 0, 950000)),
      ]);
      expect(all.map((answer) => answer.$1), unorderedEquals([200, 409]));
      w.now = w.now.add(const Duration(hours: 25));
      await w.moderator.ok('POST', path, back('d', 300000, 0, 850000));
    });

    test('споры считаются вместе с возвратами', () async {
      await limits(300000, 5000000);
      final id = await problem();
      Map<String, Object?> body(int labor) => {
        'laborBack': labor,
        'materialsBack': 0,
        'total': 950000,
        'reason': 'Кран течёт',
      };
      final path = '/staff/bookings/$id/resolve-work';
      expect(await w.moderator.fail('POST', path, body(300001)), 'refundLimit');
      final card = await w.moderator.ok('POST', path, body(250000));
      expect(card['refundLeft'], 50000);
      expect(
        await w.moderator.fail(
          'POST',
          await refundPath(id),
          back('a', 50001, 0, 700000),
        ),
        'refundLimit',
      );
    });
  });

  group('спор о неявке', () {
    String path(int id) => '/staff/bookings/$id/resolve-no-show';

    test('прав клиент: проезд возвращается', () async {
      final id = await noShow();
      final body = {'winner': 'client', 'reason': 'Мастер не доказал'};
      final card = await w.moderator.ok('POST', path(id), body);
      expect(card['dispute']['winner'], 'client');
      expect((await only(card, 'travel'))['status'], 'refunded');
      expect(w.bank.balance, 0);
      // То же ещё раз не ошибка и второй раз ничего не делает.
      await w.moderator.ok('POST', path(id), body);
      expect(await w.log('booking.resolveNoShow'), hasLength(1));
      expect(
        await w.admin.fail('POST', path(id), {...body, 'winner': 'master'}),
        'disputeResolved',
      );
    });

    test('прав мастер: проезд его, клиенту ложная жалоба', () async {
      final id = await noShow();
      await w.moderator.ok('POST', path(id), {
        'winner': 'master',
        'reason': 'Есть фото',
      });
      expect((await w.payment(id, 'travel'))['status'], 'released');
      final events = await w.db.rows('SELECT kind FROM client_events');
      expect(events.single['kind'], 'false_no_show');
      // Ошиблись: деньги ещё можно вернуть вручную.
      await w.admin.ok(
        'POST',
        await refundPath(id, 'travel'),
        back('a', 50000, 0, 50000),
      );
      expect(w.bank.balance, 0);
    });

    test('двое решили по-разному сразу: остаётся одно', () async {
      final id = await noShow();
      final all = await Future.wait([
        w.admin.send('POST', path(id), {'winner': 'client', 'reason': 'Один'}),
        w.moderator.send('POST', path(id), {
          'winner': 'master',
          'reason': 'Другой',
        }),
      ]);
      expect(all.map((answer) => answer.$1), unorderedEquals([200, 409]));
      expect(await w.log('booking.resolveNoShow'), hasLength(1));
    });

    test('спора нет: notFound', () async {
      final id = await w.accepted();
      expect(
        await w.admin.fail('POST', path(id), {
          'winner': 'client',
          'reason': 'Просто',
        }),
        'notFound',
      );
    });
  });

  group('проблема с работой', () {
    Map<String, Object?> body(int labor, int materials, [int total = 950000]) =>
        {
          'laborBack': labor,
          'materialsBack': materials,
          'total': total,
          'reason': 'Кран течёт',
        };
    String path(int id) => '/staff/bookings/$id/resolve-work';

    test('деньги делим', () async {
      final id = await problem();
      final card = await w.admin.ok('GET', '/staff/bookings/$id');
      expect(card['actions'], ['resolveWork']);
      expect(
        (card['workProblem']['labor'], card['workProblem']['materials']),
        (800000, 150000),
      );
      await w.moderator.ok('POST', path(id), body(300000, 50000));
      expect(w.bank.balance, 600000);
      await w.moderator.ok('POST', path(id), body(300000, 50000));
      expect(
        await w.admin.fail('POST', path(id), body(300000, 0)),
        'disputeResolved',
      );
      expect(w.bank.balance, 600000);
      // Потом передумали: остаток тоже можно вернуть.
      await w.admin.ok(
        'POST',
        await refundPath(id),
        back('a', 500000, 100000, 600000),
      );
      expect(w.bank.balance, 0);
    });

    test('всё мастеру и всё клиенту', () async {
      final first = await problem();
      await w.moderator.ok('POST', path(first), body(0, 0));
      expect((await w.payment(first))['status'], 'released');
      expect(w.bank.balance, 950000);
      w.now = at(5, 12);
      final second = await w.paidWork(day: 6);
      await w.act(w.client, second, 'work-problem', {'reason': 'Не то'});
      await w.moderator.ok('POST', path(second), body(800000, 150000));
      expect((await w.payment(second))['status'], 'refunded');
      expect(w.bank.balance, 950000);
    });

    test('сумма на экране устарела или больше спорной', () async {
      final id = await problem();
      expect(
        await w.admin.fail('POST', path(id), body(0, 0, 900000)),
        'refundChanged',
      );
      expect(
        await w.admin.fail('POST', path(id), body(0, 150001)),
        'refundTooMuch',
      );
    });
  });

  group('отмена и остановка', () {
    test('отменить принятый: проезд кому решили', () async {
      for (final (side, left) in [('client', 0), ('master', 50000)]) {
        final id = await w.withTravel(day: side == 'client' ? 5 : 6);
        final path = '/staff/bookings/$id/cancel';
        final body = {'travelTo': side, 'reason': 'Договорились'};
        final card = await w.moderator.ok('POST', path, body);
        expect(
          (card['status'], card['closedReason']),
          ('cancelled', 'service'),
        );
        expect(w.bank.balance, left);
        await w.moderator.ok('POST', path, body);
        expect(
          await w.admin.fail('POST', path, {
            ...body,
            'travelTo': side == 'client' ? 'master' : 'client',
          }),
          'bookingChanged',
        );
        expect(w.bank.balance, left);
      }
      expect(await w.log('booking.cancel'), hasLength(2));
      expect(await w.db.rows('SELECT * FROM rating_events'), isEmpty);
      expect(await w.db.rows('SELECT * FROM client_events'), isEmpty);
    });

    test('мастер уже работает: отменить нельзя', () async {
      final id = await w.working();
      expect(
        await w.admin.fail('POST', '/staff/bookings/$id/cancel', {
          'reason': 'Отмена',
        }),
        'bookingChanged',
      );
    });

    test('остановить деньги: сами мастеру не уйдут', () async {
      final id = await w.paidWork();
      await w.act(w.master, id, 'finish');
      final path = '/staff/bookings/$id/hold';
      var card = await w.admin.ok('GET', '/staff/bookings/$id');
      expect(card['actions'], ['hold']);
      card = await w.moderator.ok('POST', path, {'reason': 'Похоже на обман'});
      expect(card['workProblem']['openedBy'], 'staff');
      expect(card['actions'], ['resolveWork']);
      await w.moderator.ok('POST', path, {'reason': 'Похоже на обман'});
      expect(await w.log('booking.hold'), hasLength(1));
      w.now = at(20, 10);
      await w.client.ok('GET', '/bookings/$id');
      await closeOverdue(w.db, w.now);
      expect((await w.payment(id))['status'], 'disputed');
      // Платить уже не за что останавливать.
      final other = await w.accepted(day: 25);
      expect(
        await w.admin.fail('POST', '/staff/bookings/$other/hold', {
          'reason': 'Проверка',
        }),
        'bookingChanged',
      );
    });

    test('приняли и остановили одновременно: деньги в одном месте', () async {
      final id = await w.paidWork();
      await Future.wait([
        w.client.send('POST', '/bookings/$id/finish'),
        w.admin.send('POST', '/staff/bookings/$id/hold', {
          'reason': 'Проверка',
        }),
      ]);
      final row = await w.payment(id);
      final problems = await w.db.rows('SELECT * FROM work_problems');
      expect((
        row['status'],
        problems.length,
      ), anyOf(('released', 0), ('disputed', 1)));
    });
  });

  group('права', () {
    test('свои заказы не трогаем и не видим', () async {
      final id = await w.released();
      await addStaff(w.db, w.clientId, StaffRole.admin);
      for (final (path, body) in [
        (await refundPath(id), back('a', 1000, 0, 950000)),
        ('/staff/bookings/$id/cancel', {'reason': 'Отмена'}),
        ('/staff/bookings/$id/hold', {'reason': 'Отмена'}),
      ]) {
        expect(await w.client.fail('POST', path, body), 'ownCase');
      }
      expect(await w.client.fail('GET', '/staff/bookings/$id'), 'ownCase');
    });

    test('не сотруднику закрыто, без причины нельзя', () async {
      final id = await w.released();
      for (final path in [
        await refundPath(id),
        for (final name in [
          'cancel',
          'hold',
          'resolve-work',
          'resolve-no-show',
        ])
          '/staff/bookings/$id/$name',
      ]) {
        expect(
          await w.client.fail('POST', path, {'reason': 'Хочу'}),
          'staffOnly',
        );
        expect(await w.admin.fail('POST', path, {}), 'reasonRequired');
      }
      expect(
        await w.client.fail('GET', '/staff/disputes?kind=work'),
        'staffOnly',
      );
    });

    test('сняли с роли, пока возврат ждал: не проходит', () async {
      final path = await refundPath(await w.released());
      late Future<(int, Map<String, dynamic>)> waiting;
      await w.db.runTx((Session tx) async {
        await tx.rows(
          'UPDATE staff SET removed_at = now() WHERE user_id = @id',
          {'id': w.moderatorId},
        );
        waiting = w.moderator.send('POST', path, back('a', 1000, 0, 950000));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      expect((await waiting).$2['error'], 'staffOnly');
      expect(w.bank.balance, 950000);
    });
  });

  test('очередь: открытые старые сверху, решённые уходят', () async {
    final id = await problem();
    Future<List<dynamic>> list(String query) async =>
        (await w.moderator.ok('GET', '/staff/disputes?$query'))['items']
            as List<dynamic>;
    final open = (await list('kind=work')).single;
    expect((open['bookingId'], open['amount']), (id, 950000));
    expect((open['reason'], open['own']), ('Течёт', false));
    expect(await list('kind=noShow'), isEmpty);
    expect('$open', isNot(contains('дом 12')));
    await w.moderator.ok('POST', '/staff/bookings/$id/resolve-work', {
      'laborBack': 0,
      'materialsBack': 0,
      'total': 950000,
      'reason': 'Всё хорошо',
    });
    expect(await list('kind=work'), isEmpty);
    expect((await list('kind=work&state=closed')).single['winner'], 'master');
    expect(
      await w.moderator.fail('GET', '/staff/disputes?kind=other'),
      'badRequest',
    );
  });
}
