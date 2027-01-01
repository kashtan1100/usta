import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'booking_actions.dart';
import 'booking_create.dart';
import 'booking_view.dart';
import 'db.dart';
import 'deadlines.dart';
import 'estimates.dart';
import 'http.dart';
import 'payments.dart';
import 'schedule.dart';
import 'visits.dart';

/// Запись к мастеру: от заявки до отзыва. Что и когда можно, решает [Visit].
///
/// Каждый адрес отвечает только участнику записи, остальным notFound.
void addBookingRoutes(
  Router router,
  Pool<void> db,
  Payments payments,
  Clock clock,
) {
  /// Свои записи с обеих сторон, поле `side` говорит, кто я в этой записи.
  router.get('/bookings', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    return json(await loadBookings(db, payments, user, now));
  });

  /// Записи за месяц для календаря: `?side=client&month=2027-01`.
  /// `first` и `last`: до каких дней его есть смысл листать.
  router.get('/bookings/month', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    final month = parseDay('${request.url.queryParameters['month']}-01');
    await closeOverdue(db, now);
    return json(
      await loadMonth(db, payments, user, _side(request), month, now),
    );
  });

  /// Закрытые записи, сначала новые. Дальше: `before` из прошлого ответа.
  /// `done=true`: только законченные.
  router.get('/bookings/history', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    return json(
      await loadHistory(
        db,
        payments,
        user,
        _side(request),
        now,
        before: queryId(request, 'before'),
        onlyDone: request.url.queryParameters['done'] == 'true',
      ),
    );
  });

  router.get('/bookings/<id|[0-9]+>', (Request request, String id) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    return json(await loadBooking(db, payments, user, _id(id), now));
  });

  /// Свободные и занятые окна мастера этой записи: для переноса. В отличие
  /// от `/masters/<id>/slots` видны и на паузе: заявка уже есть.
  router.get('/bookings/<id|[0-9]+>/slots', (Request request, String id) async {
    final user = await requireUser(request, db);
    final now = clock();
    await closeOverdue(db, now);
    final booking = await db.row(
      'SELECT master_id FROM bookings WHERE id = @id '
      'AND (client_id = @user OR master_id = @user)',
      {'id': _id(id), 'user': user},
    );
    if (booking == null) throw ApiError.notFound;
    return json(await slotsJson(db, booking['master_id'] as int, now));
  });

  /// Черновик сметы или дополнения: считает и проверяет время, но ничего
  /// не сохраняет. Тело как у `estimate`, `works` может не быть.
  router.post('/bookings/<id|[0-9]+>/estimate-draft', (
    Request request,
    String id,
  ) async {
    final user = await requireUser(request, db);
    final now = clock();
    final body = await readJson(request);
    await closeOverdue(db, now);
    final row = await db.row(
      "SELECT $visitColumns, 'master' AS side, b.master_id "
      'FROM bookings b WHERE b.id = @id AND b.master_id = @user',
      {'id': _id(id), 'user': user},
    );
    if (row == null) throw ApiError.notFound;
    final settings = await Settings.load(db);
    final time = await MasterTime.load(db, user, now);
    final visit = Visit(row, settings, canPay: payments.isOn);
    visit.estimates.addOpenTime(time, now);
    final refusal = visit.refusal(
      visit.estimates.main == null
          ? BookingAction.estimate
          : BookingAction.extra,
      now,
    );
    if (refusal != null) throw refusal;
    final draft = await readDraft(db, visit, body, settings, isPreview: true);
    final plan = planDraft(visit, draft, time, now);
    final fee =
        (await db.row('SELECT service_fee(@labor::int) AS fee', {
              'labor': draft.labor,
            }))!['fee']
            as int;
    return json({
      'labor': draft.labor,
      'materials': draft.materials,
      'total': draft.total,
      'fee': fee,
      'payout': draft.total - fee,
      'hourPrice': draft.hourPrice,
      'times': timesJson(plan.times),
      'endsAt': plan.times.lastOrNull?.end,
      // false: на пути принятая запись. Подойдут окна из suggested.
      'timeOk': plan.isOk && plan.missing == 0,
      // Скольких минут не хватает в окнах, которые выбрал мастер.
      'missingMinutes': plan.missing,
      'suggested': plan.isOk ? null : plan.suggestedJson,
    });
  });

  router.post('/bookings', (Request request) async {
    final user = await requireUser(request, db);
    final now = clock();
    final id = await createBooking(
      db,
      payments,
      user,
      await readJson(request),
      now,
    );
    return json(await loadBooking(db, payments, user, id, now));
  });

  for (final action in BookingAction.values) {
    router.post('/bookings/<id|[0-9]+>/${action.path}', (
      Request request,
      String id,
    ) async {
      final user = await requireUser(request, db);
      final now = clock();
      // Остальным действиям тело не нужно.
      final body = switch (action) {
        BookingAction.arrive ||
        BookingAction.dispute ||
        BookingAction.offer ||
        BookingAction.propose ||
        BookingAction.take ||
        BookingAction.choose ||
        BookingAction.spare ||
        BookingAction.shift ||
        BookingAction.workOffer ||
        BookingAction.workAccept ||
        BookingAction.workPay ||
        BookingAction.workOwn ||
        BookingAction.workProblem ||
        BookingAction.estimate ||
        BookingAction.extra ||
        BookingAction.estimateAccept ||
        BookingAction.estimateChange ||
        BookingAction.estimateDecline ||
        BookingAction.review => await readJson(request),
        // Тело есть, если принимают цену или мастер меняет часы.
        BookingAction.accept => await readJson(request, optional: true),
        _ => const <String, dynamic>{},
      };
      await changeBooking(db, payments, user, _id(id), action, body, now);
      // Списать или вернуть, если это действие так решило. Не вышло: запись
      // уже сохранена, и сервер попробует ещё раз сам.
      await payments.settle(db, booking: _id(id));
      return json(await loadBooking(db, payments, user, _id(id), now));
    });
  }
}

int _id(String text) => int.tryParse(text) ?? (throw ApiError.notFound);

/// С чьей стороны смотрим: мои заявки или заявки ко мне.
String _side(Request request) {
  final side = request.url.queryParameters['side'];
  return sides.contains(side) ? side! : throw ApiError.badRequest;
}
