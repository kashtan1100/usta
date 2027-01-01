import 'package:test/test.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/reliability.dart';
import 'package:usta_server/staff.dart';

import 'helpers.dart';
import 'staff_world.dart';

/// Исправления: анкета, работы, пауза, отзывы и события рейтинга.
void main() {
  final w = StaffWorld()..prepare();
  const why = {'reason': 'Жалоба клиента'};

  Future<Row> page() => w.client.ok('GET', '/masters/${w.masterId}');
  Future<int> work() async => (await page())['works'].single['id'] as int;

  test('анкета: меняем только присланное, в журнале было и стало', () async {
    final path = '/staff/masters/${w.masterId}';
    final card = await w.moderator.ok('PATCH', path, {
      ...why,
      'fullName': 'Шерзод К.',
      'about': 'Ставлю краны',
      'districts': 'Чиланзар',
    });
    expect(card['master']['fullName'], 'Шерзод К.');
    expect(card['master']['experience'], 'over9');
    final seen = await page();
    expect((seen['name'], seen['about']), ('Шерзод К.', 'Ставлю краны'));
    // Район тот же, его в журнале нет.
    final log = (await w.log('master.edit')).single;
    expect(log['before'], {'full_name': 'Шерзод Каримов', 'about': ''});
    expect(log['after'], {'full_name': 'Шерзод К.', 'about': 'Ставлю краны'});
    await w.moderator.ok('PATCH', path, {...why, 'fullName': 'Шерзод К.'});
    expect(await w.log('master.edit'), hasLength(1));
    await w.moderator.ok('PATCH', path, {
      ...why,
      'trades': ['plumber', 'electrician'],
    });
    for (final wrong in [
      {'trades': <String>[]},
      {
        'trades': ['cook'],
      },
      {'experience': 'много'},
      {'fullName': ''},
    ]) {
      expect(
        await w.moderator.fail('PATCH', path, {...why, ...wrong}),
        'badRequest',
      );
    }
    expect((await page())['trades'], ['plumber', 'electrician']);
  });

  test('работа: исправить, спрятать и вернуть', () async {
    final id = await work();
    var card = await w.moderator.ok('PATCH', '/staff/works/$id', {
      ...why,
      'title': 'Душ',
      'price': 5000000,
      'done': ['Плитка'],
    });
    expect(card['master']['works'].single['title'], 'Душ');
    expect((await page())['works'].single['price'], 5000000);

    for (var i = 0; i < 2; i++) {
      card = await w.moderator.ok('POST', '/staff/works/$id/hide', why);
    }
    expect(card['master']['works'].single['hidden'], true);
    expect(await w.log('work.hide'), hasLength(1));
    expect((await page())['works'], isEmpty);
    // Сам мастер её видит, заказать по ней нельзя.
    final me = await w.master.ok('GET', '/me');
    expect(me['master']['works'].single['hidden'], true);
    expect(
      await w.client.fail('POST', '/chats/master/${w.masterId}/messages', {
        'key': 'a',
        'text': 'Хочу так же',
        'workId': id,
      }),
      'badRequest',
    );
    await w.moderator.ok('POST', '/staff/works/$id/show', why);
    expect((await page())['works'], hasLength(1));
  });

  test('отзыв: спрятали, и рейтинг сразу другой; вернули, и прежний', () async {
    final id = await w.released();
    await w.act(w.client, id, 'review', {'stars': 1, 'text': 'Ругань'});
    final before = await page();
    expect(before['reviewsCount'], 1);
    final path = '/staff/reviews/$id';
    final card = await w.moderator.ok('POST', '$path/hide', why);
    expect(card['review']['hidden'], true);
    final after = await page();
    expect(after['reviewsCount'], 0);
    expect(after['reviews'], isEmpty);
    expect(after['rating'], isNot(before['rating']));
    final list = await w.client.ok('GET', '/masters/${w.masterId}/reviews');
    expect('${list['items']}${list['byStars']}', '[]{}');
    final votes = (await w.master.ok('GET', '/me/rating'))['items'] as List;
    final vote = votes.singleWhere((row) => row['kind'] == 'review');
    expect(
      (vote['voided'], vote['counted'], vote['delta']),
      (true, false, null),
    );
    // Автор свой видит, мастер нет, второй оставить нельзя.
    expect((await w.client.ok('GET', '/bookings/$id'))['review'], isNotNull);
    expect((await w.master.ok('GET', '/bookings/$id'))['review'], isNull);
    expect(
      (await w.client.send('POST', '/bookings/$id/review', {'stars': 2})).$1,
      409,
    );
    await w.moderator.ok('POST', '$path/hide', why);
    expect(await w.log('review.hide'), hasLength(1));
    await w.moderator.ok('POST', '$path/show', why);
    expect((await page())['rating'], before['rating']);
  });

  test('ошибочная неявка: ни в рейтинге, ни в надёжности', () async {
    final id = await w.accepted();
    w.now = at(5, 13);
    await w.act(w.client, id, 'no-show');
    w.now = at(12, 10);
    Future<int> points() async => (await w.db.row(
      'SELECT points::int AS points '
      'FROM master_reliability(@now::timestamptz, @id)',
      {'now': w.now, 'id': w.masterId},
    ))!['points'];
    expect(await points(), greaterThan(0));
    expect((await page())['noShow'], 1);
    final card = await w.moderator.ok('GET', '/staff/bookings/$id');
    final event = card['ratingEvents'].single['id'];
    final path = '/staff/rating-events/$event';
    final fixed = await w.moderator.ok('POST', '$path/void', why);
    expect(fixed['ratingEvents'].single['voided'], true);
    expect(await points(), 0);
    expect((await page())['noShow'], 0);
    await w.moderator.ok('POST', '$path/void', why);
    expect(await w.log('ratingEvent.void'), hasLength(1));
    await w.moderator.ok('POST', '$path/restore', why);
    expect(await points(), greaterThan(0));
  });

  test('пауза снята и сразу не начинается снова', () async {
    for (var i = 0; i < 12; i++) {
      final client = await addUser(w.db);
      final id = await addBooking(
        w.db,
        client: client,
        master: w.masterId,
        day: i,
        status: 'declined',
      );
      await w.db.rows(
        'INSERT INTO booking_events (booking_id, kind, actor, at) '
        "VALUES (@id, 'declined', 'master', @at::timestamptz)",
        {'id': id, 'at': w.now.subtract(const Duration(hours: 1))},
      );
    }
    await startPauses(w.db, w.now);
    expect((await page())['paused'], true);
    final path = '/staff/masters/${w.masterId}/unpause';
    final card = await w.moderator.ok('POST', path, why);
    expect(card['master']['pausedUntil'], isNull);
    await startPauses(w.db, w.now.add(const Duration(minutes: 1)));
    w.now = w.now.add(const Duration(minutes: 1));
    expect((await page())['paused'], false);
    await w.moderator.ok('POST', path, why);
    expect(await w.log('master.unpause'), hasLength(1));
  });

  test('себя не исправляют, чужим закрыто, без причины нельзя', () async {
    final id = await w.released();
    await w.act(w.client, id, 'review', {'stars': 1});
    final event = (await w.db.row(
      'SELECT id FROM rating_events LIMIT 1',
    ))!['id'];
    final paths = [
      ('PATCH', '/staff/masters/${w.masterId}'),
      ('POST', '/staff/masters/${w.masterId}/unpause'),
      ('PATCH', '/staff/works/${await work()}'),
      ('POST', '/staff/works/${await work()}/hide'),
      ('POST', '/staff/reviews/$id/hide'),
      ('POST', '/staff/rating-events/$event/void'),
    ];
    for (final (method, path) in paths) {
      expect(await w.client.fail(method, path, why), 'staffOnly');
      expect(await w.moderator.fail(method, path, {}), 'reasonRequired');
      final missing = path.replaceFirst(RegExp(r'\d+'), '999999');
      expect(await w.moderator.fail(method, missing, why), 'notFound');
    }
    await addStaff(w.db, w.masterId, StaffRole.admin);
    for (final (method, path) in paths) {
      expect(await w.master.fail(method, path, why), 'ownCase', reason: path);
    }
    expect((await page())['reviewsCount'], 1);
  });
}
