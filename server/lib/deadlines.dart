import 'dart:async';
import 'dart:io';

import 'package:postgres/postgres.dart';

import 'db.dart';
import 'estimates.dart';
import 'moves.dart';
import 'payments.dart';
import 'reliability.dart';
import 'schedule.dart';

/// Закрывает всё, у чего вышел срок. Возвращает, сколько их было.
///
/// - Мастер не ответил: время закрепляется за тем, кто просил его раньше,
///   событие `no_answer`. Остальным подбирают другое: [acceptSilent].
/// - Договаривались о проезде, и кто-то промолчал: `expired`, без событий.
/// - Не предложили или не выбрали другое время: [closeMoves].
/// - Время прошло, а что было, никто не сказал: `closed`, на рейтинг не влияет.
/// - Мастер пришёл, но ни сметы, ни конца работы нет: `done`. Если клиент уже
///   заплатил, сроки другие: [closeEstimates].
/// - Неявку никто не оспорил: плату за проезд пора вернуть.
///
/// Каждый срок это один запрос или одна транзакция: статус, журнал и событие
/// рейтинга появляются вместе. Вызывать можно сколько угодно раз
/// и одновременно, второй раз ту же запись запрос уже не найдёт. Время событий
/// это срок, а не момент вызова: сервер мог быть выключен.
///
/// Записи везде блокируем по возрастанию id, как и [lockMaster].
Future<int> closeOverdue(Pool<void> db, DateTime now) async {
  final answered = await acceptSilent(db, now);
  final moves = await closeMoves(db, now);
  final estimates = await closeEstimates(db, now);
  // Пока идёт списание, срок ответа ни при чём: согласились вовремя.
  // Но после начала окна заявка закрывается в любом случае, а деньги,
  // если их всё-таки спишут, вернёт `Payments`.
  final silent = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings b
      WHERE status = 'pending' AND travel_level IN ('outside', 'unknown')
        AND (starts_at <= @now::timestamptz
          OR respond_by <= @now::timestamptz AND NOT EXISTS (
            SELECT 1 FROM payments
            WHERE booking_id = b.id AND kind = 'travel'
              AND status = 'charging'))
      ORDER BY id FOR UPDATE
    ), late AS (
      UPDATE bookings b SET status = 'expired'
      FROM due WHERE b.id = due.id
      RETURNING b.id, b.respond_by
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'expired', 'system', respond_by FROM late
    )
    SELECT id FROM late
    ''',
    {'now': now},
  );
  final forgotten = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings
      WHERE status = 'accepted' AND ends_at + make_interval(hours =>
        (SELECT value FROM settings WHERE key = 'auto_close_hours'))
        <= @now::timestamptz
      ORDER BY id FOR UPDATE
    ), old AS (
      UPDATE bookings b SET status = 'closed'
      FROM due WHERE b.id = due.id
      RETURNING b.id, b.ends_at + make_interval(hours =>
        (SELECT value FROM settings WHERE key = 'auto_close_hours')) AS at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'auto_closed', 'system', at FROM old
    ), refund AS (
      UPDATE payments p SET status = 'refunding', tried_at = NULL
      FROM old WHERE p.booking_id = old.id AND p.kind = 'travel'
        AND p.status = 'paid'
      RETURNING old.id, old.at
    ), refund_journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'travel_refunding', 'system', at FROM refund
    )
    SELECT id FROM old
    ''',
    {'now': now},
  );
  final finished = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT id FROM bookings b
      WHERE status = 'working' AND arrived_at + make_interval(days =>
        (SELECT value FROM settings WHERE key = 'auto_done_days'))
        <= @now::timestamptz
        AND NOT EXISTS (SELECT 1 FROM payments WHERE booking_id = b.id
          AND kind = 'work' AND status <> 'failed')
        AND NOT EXISTS (SELECT 1 FROM estimates WHERE booking_id = b.id
          AND status IN ('offered', 'change', 'approved'))
      ORDER BY id FOR UPDATE
    ), old AS (
      UPDATE bookings b SET status = 'done', finished_at = arrived_at
        + make_interval(days =>
          (SELECT value FROM settings WHERE key = 'auto_done_days'))
      FROM due WHERE b.id = due.id
      RETURNING b.id, b.finished_at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'auto_done', 'system', finished_at FROM old
    )
    SELECT id FROM old
    ''',
    {'now': now},
  );
  // Спор переводит платёж в `disputed`, поэтому сюда попадает либо он,
  // либо возврат, даже если случились одновременно.
  final missed = await db.rows(
    '''
    WITH due AS MATERIALIZED (
      SELECT b.id, b.no_show_at FROM bookings b
      WHERE b.status = 'no_show'
        AND b.no_show_at + make_interval(hours =>
          (SELECT value FROM settings WHERE key = 'dispute_hours'))
          < @now::timestamptz
        AND EXISTS (SELECT 1 FROM payments p WHERE p.booking_id = b.id
          AND p.kind = 'travel' AND p.status = 'paid')
      ORDER BY b.id FOR UPDATE
    ), refund AS (
      UPDATE payments p SET status = 'refunding', tried_at = NULL
      FROM due b
      WHERE b.id = p.booking_id AND p.kind = 'travel' AND p.status = 'paid'
      RETURNING b.id, b.no_show_at + make_interval(hours =>
        (SELECT value FROM settings WHERE key = 'dispute_hours')) AS at
    ), journal AS (
      INSERT INTO booking_events (booking_id, kind, actor, at)
      SELECT id, 'travel_refunding', 'system', at FROM refund
    )
    SELECT id FROM refund
    ''',
    {'now': now},
  );
  return answered +
      moves +
      estimates +
      silent.length +
      forgotten.length +
      finished.length +
      missed.length;
}

/// Следит за сроками, пока сервер работает, даже если приложения закрыты.
/// Первый раз сразу: пока сервер был выключен, сроки могли пройти.
/// [onError]: не получилось, скорее всего, отключилась база.
/// Здесь же доделываются платежи и начинаются паузы мастеров.
Timer watchOverdue(
  Pool<void> db, {
  required Payments payments,
  Clock clock = DateTime.now,
  Duration every = const Duration(seconds: 10),
  Future<void> Function()? onError,
}) {
  var busy = false;
  Future<void> check() async {
    if (busy) return;
    busy = true;
    try {
      await closeOverdue(db, clock());
      await startPauses(db, clock());
      await payments.settle(db);
    } catch (error) {
      // База недоступна: попробуем в следующий раз.
      stderr.writeln('Сроки записей: $error');
      try {
        await onError?.call();
      } catch (error) {
        stderr.writeln(error);
      }
    } finally {
      busy = false;
    }
  }

  unawaited(check());
  return Timer.periodic(every, (_) => check());
}
