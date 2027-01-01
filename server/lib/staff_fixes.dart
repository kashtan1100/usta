import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'db.dart';
import 'http.dart';
import 'moves.dart';
import 'payments.dart';
import 'schedule.dart';
import 'staff.dart';
import 'staff_bookings.dart';
import 'staff_people.dart';

/// Исправления: анкета и работы мастера, пауза, отзывы и события рейтинга.
///
/// Ничего не удаляем: спрятанное и отменённое можно вернуть. То же самое ещё
/// раз не ошибка и в журнал второй раз не пишется.
void addStaffFixRoutes(
  Router router,
  Pool<void> db,
  Payments payments,
  Clock clock,
) {
  /// Общий ход: замок сотрудника и [change] одной транзакцией. Возвращает
  /// то, что вернул [change].
  Future<int> run(
    Request request,
    Future<int> Function(_Fix fix, Row body) change,
  ) async {
    final staff = await requireStaff(request, db);
    final body = await readJson(request);
    final reason = readReason(body);
    return db.runTx(
      (tx) async =>
          change(_Fix(tx, await lockStaff(tx, staff), reason, clock()), body),
    );
  }

  /// Правка мастера [change] отвечает карточкой человека.
  void master(
    String method,
    String path,
    Future<int> Function(_Fix fix, int id, Row body) change,
  ) => router.add(method, path, (Request request, String id) async {
    final user = await run(
      request,
      (fix, body) => change(fix, pathId(id), body),
    );
    final staff = await requireStaff(request, db);
    return json(await staffUser(db, staff, user, clock()));
  });

  /// Правка отзыва или рейтинга [change] отвечает заказом.
  void booking(
    String path,
    Future<int> Function(_Fix fix, int id, Row body) change,
  ) => router.post(path, (Request request, String id) async {
    final booking = await run(
      request,
      (fix, body) => change(fix, pathId(id), body),
    );
    final staff = await requireStaff(request, db);
    return json(await staffBooking(db, payments, staff, booking, clock()));
  });

  master(
    'PATCH',
    '/staff/masters/<id|[0-9]+>',
    (fix, id, body) => fix.editMaster(id, body),
  );
  master(
    'POST',
    '/staff/masters/<id|[0-9]+>/unpause',
    (fix, id, _) => fix.unpause(id),
  );
  master(
    'PATCH',
    '/staff/works/<id|[0-9]+>',
    (fix, id, body) => fix.editWork(id, body),
  );
  for (final (name, isHidden) in [('hide', true), ('show', false)]) {
    master(
      'POST',
      '/staff/works/<id|[0-9]+>/$name',
      (fix, id, _) => fix.hideWork(id, isHidden: isHidden),
    );
    booking(
      '/staff/reviews/<id|[0-9]+>/$name',
      (fix, id, _) => fix.hideReview(id, isHidden: isHidden),
    );
  }
  for (final (name, isVoid) in [('void', true), ('restore', false)]) {
    booking(
      '/staff/rating-events/<id|[0-9]+>/$name',
      (fix, id, _) => fix.voidEvent(id, isVoid: isVoid),
    );
  }
}

/// Одно исправление внутри транзакции. Каждое возвращает, чью карточку
/// показать: номер мастера или заказа.
class _Fix {
  _Fix(this._tx, this._staff, this._reason, this._now);

  final Session _tx;
  final Staff _staff;
  final String _reason;
  final DateTime _now;

  Future<void> _log(
    String action, {
    required String target,
    required int id,
    required int master,
    int? booking,
    Object? before,
    Object? after,
  }) => logStaff(
    _tx,
    _staff,
    action: action,
    target: target,
    targetId: id,
    userId: master,
    bookingId: booking,
    before: before,
    after: after,
    reason: _reason,
    at: _now,
  );

  /// Меняет в таблице [table] только то, что и правда другое, и пишет это
  /// в журнал. [values]: новые значения по именам колонок.
  Future<void> _update(
    String table,
    Row old,
    Map<String, Object?> values,
    String action, {
    required String target,
    required int master,
  }) async {
    final changed = {
      for (final MapEntry(:key, :value) in values.entries)
        if (jsonText(old[key]) != jsonText(value)) key: value,
    };
    if (changed.isEmpty) return;
    await _tx.rows(
      'UPDATE $table SET '
      '${changed.keys.map((key) => '$key = @$key').join(', ')} WHERE id = @id',
      {
        'id': old['id'],
        for (final MapEntry(:key, :value) in changed.entries)
          key: value is List<String> ? textArray(value) : value,
      },
    );
    await _log(
      action,
      target: target,
      id: old['id'] as int,
      master: master,
      before: {for (final key in changed.keys) key: old[key]},
      after: changed,
    );
  }

  /// Анкета. Цены и точку на карте мастер ставит сам.
  Future<int> editMaster(int id, Row body) async {
    final old = await _tx.row(
      'SELECT id, full_name, trades, other_trade, about, experience, districts '
      'FROM masters WHERE id = @id FOR NO KEY UPDATE',
      {'id': id},
    );
    if (old == null) throw ApiError.notFound;
    checkNotOwn(_staff, [id]);
    final values = {
      if (body.containsKey('fullName'))
        'full_name': body.text('fullName', max: 80),
      if (body.containsKey('trades'))
        'trades': body.texts('trades').toSet().toList(),
      if (body.containsKey('otherTrade'))
        'other_trade': body.flag('otherTrade'),
      if (body.containsKey('about'))
        'about': body.text('about', max: 2000, required: false),
      if (body.containsKey('experience'))
        'experience': body.oneOf('experience', experienceNames),
      if (body.containsKey('districts')) 'districts': body.text('districts'),
    };
    final next = {...old, ...values};
    final trades = (next['trades'] as List).cast<String>();
    if (!tradeNames.containsAll(trades) ||
        trades.isEmpty && !(next['other_trade'] as bool)) {
      throw ApiError.badRequest;
    }
    await _update(
      'masters',
      old,
      values,
      'master.edit',
      target: 'master',
      master: id,
    );
    return id;
  }

  /// Снимает паузу. Что было до неё, в счёт надёжности уже не идёт, поэтому
  /// новая сразу не начнётся.
  Future<int> unpause(int id) async {
    checkNotOwn(_staff, [id]);
    if (!await lockMaster(_tx, id)) throw ApiError.notFound;
    final row = await _tx.row(
      'SELECT id, ends_at FROM master_pauses WHERE master_id = @id '
      'AND starts_at <= @now::timestamptz AND ends_at > @now::timestamptz '
      'FOR UPDATE',
      {'id': id, 'now': _now},
    );
    if (row == null) return id;
    await _tx.rows(
      'UPDATE master_pauses SET ends_at = @now::timestamptz WHERE id = @id',
      {'id': row['id'], 'now': _now},
    );
    await _log(
      'master.unpause',
      target: 'master',
      id: id,
      master: id,
      before: {'until': row['ends_at']},
    );
    return id;
  }

  Future<Row> _work(int id) async {
    final row = await _tx.row(
      'SELECT id, master_id, title, category, term_hours, price, done, '
      'hidden_at FROM works WHERE id = @id FOR UPDATE',
      {'id': id},
    );
    if (row == null) throw ApiError.notFound;
    checkNotOwn(_staff, [row['master_id'] as int]);
    return row;
  }

  Future<int> editWork(int id, Row body) async {
    final old = await _work(id);
    final master = old['master_id'] as int;
    await _update(
      'works',
      old,
      {
        if (body.containsKey('title')) 'title': body.text('title', max: 60),
        if (body.containsKey('category'))
          'category': body.text('category', max: 30),
        if (body.containsKey('termHours'))
          'term_hours': body.integer('termHours', min: 1, max: 24 * 999),
        if (body.containsKey('price')) 'price': body.integer('price', min: 1),
        if (body.containsKey('done'))
          'done': body.texts('done', maxCount: 50, max: 500),
      },
      'work.edit',
      target: 'work',
      master: master,
    );
    return master;
  }

  /// Спрятанную работу видит только сам мастер и сотрудники.
  Future<int> hideWork(int id, {required bool isHidden}) async {
    final old = await _work(id);
    final master = old['master_id'] as int;
    if ((old['hidden_at'] != null) == isHidden) return master;
    await _tx.rows(
      'UPDATE works SET hidden_at = @at::timestamptz WHERE id = @id',
      {'id': id, 'at': isHidden ? _now : null},
    );
    await _log(
      isHidden ? 'work.hide' : 'work.show',
      target: 'work',
      id: id,
      master: master,
      after: {'title': old['title']},
    );
    return master;
  }

  /// Спрятанный отзыв не виден и в рейтинг не идёт. Второй оставить нельзя.
  Future<int> hideReview(int booking, {required bool isHidden}) async {
    final row = await _tx.row(
      'SELECT stars, hidden_at FROM reviews WHERE booking_id = @id FOR UPDATE',
      {'id': booking},
    );
    final (client: _, :master) = await bookingPeople(_tx, _staff, booking);
    if (row == null) throw ApiError.notFound;
    if ((row['hidden_at'] != null) == isHidden) return booking;
    await _tx.rows(
      'UPDATE reviews SET hidden_at = @at::timestamptz WHERE booking_id = @id',
      {'id': booking, 'at': isHidden ? _now : null},
    );
    await _log(
      isHidden ? 'review.hide' : 'review.show',
      target: 'review',
      id: booking,
      master: master,
      booking: booking,
      after: {'stars': row['stars']},
    );
    return booking;
  }

  /// Ошибочное событие рейтинга не считать или снова считать. Неявка уходит
  /// и из надёжности.
  Future<int> voidEvent(int id, {required bool isVoid}) async {
    final row = await _tx.row(
      'SELECT booking_id, kind, voided_at FROM rating_events WHERE id = @id '
      'FOR UPDATE',
      {'id': id},
    );
    if (row == null) throw ApiError.notFound;
    final booking = row['booking_id'] as int;
    final (client: _, :master) = await bookingPeople(_tx, _staff, booking);
    if ((row['voided_at'] != null) == isVoid) return booking;
    await _tx.rows(
      'UPDATE rating_events SET voided_at = @at::timestamptz WHERE id = @id',
      {'id': id, 'at': isVoid ? _now : null},
    );
    await _log(
      isVoid ? 'ratingEvent.void' : 'ratingEvent.restore',
      target: 'ratingEvent',
      id: id,
      master: master,
      booking: booking,
      after: {'kind': row['kind']},
    );
    return booking;
  }
}
