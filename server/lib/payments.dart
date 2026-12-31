import 'dart:io';

import 'package:postgres/postgres.dart';

import 'config.dart';
import 'db.dart';
import 'schedule.dart';

/// Плата за проезд: списать, вернуть, отдать мастеру.
///
/// Состояния и порядок шагов описаны у таблицы `payments` в миграции 007,
/// за порядком следит сама база. Данные карт сервер не принимает и не хранит:
/// их вводят только на странице провайдера.

/// Одно списание. По [key] провайдер узнаёт повтор: сколько бы раз его
/// ни попросили, спишет и вернёт он один раз.
typedef Charge = ({String key, int bookingId, int amount});

enum ChargeResult {
  paid,

  /// Не прошло. Следующая попытка придёт с другим `key`.
  failed,

  /// Ещё неизвестно: спросим с тем же `key` позже.
  waiting,
}

/// Сервис оплаты. Payme или Click подключать здесь: свой класс
/// и строка в [paymentsFrom].
///
/// Ошибка в любом методе значит «неизвестно, прошло ли»: сервер повторит
/// с тем же ключом.
abstract interface class PaymentProvider {
  /// Пишется в таблицу: возвращать должен тот, кто списал.
  String get name;

  Future<ChargeResult> charge(Charge charge);

  /// Вернуть всё списанное.
  Future<void> refund(Charge charge);
}

/// Тестовая оплата: денег нет, всё сразу «прошло». Цена, которая кончается
/// на 13, в первый раз не проходит, а со второго проходит: так видно экраны.
class TestPayments implements PaymentProvider {
  static const testName = 'test';

  final _refused = <int>{};

  @override
  String get name => testName;

  @override
  Future<ChargeResult> charge(Charge charge) async =>
      charge.amount % 100 == 13 && _refused.add(charge.bookingId)
      ? ChargeResult.failed
      : ChargeResult.paid;

  @override
  Future<void> refund(Charge charge) async {}
}

/// Настоящего провайдера пока нет, тестовый только при `DEV=true`.
PaymentProvider? paymentsFrom(Config config) =>
    config.isDev ? TestPayments() : null;

/// Платежи записей. Списывает и возвращает [settle], остальное только
/// отмечает в базе, что пора это сделать.
class Payments {
  Payments(this.provider, {this.clock = DateTime.now});

  final PaymentProvider? provider;
  final Clock clock;

  /// Без провайдера назвать цену и заплатить нельзя.
  bool get isOn => provider != null;

  /// Новая попытка. Вызывать там же, где меняем запись: в её транзакции
  /// и под её замком. Второй раз за ту же запись не даст база.
  Future<void> begin(Session tx, int booking, int amount, DateTime now) =>
      tx.rows(
        'INSERT INTO payments (booking_id, provider, amount, created_at) '
        'VALUES (@booking, @provider, @amount, @now::timestamptz)',
        {
          'booking': booking,
          'provider': provider!.name,
          'amount': amount,
          'now': now,
        },
      );

  /// Обращается к провайдеру за всем, что начато: новое сразу, без ответа
  /// раз в минуту. С [booking] только за эту запись.
  ///
  /// Вызывать можно сколько угодно раз и одновременно. Сервер выключился
  /// посередине: доделает после запуска.
  Future<void> settle(Pool<void> db, {int? booking}) async {
    final provider = this.provider;
    if (provider == null) return;
    final rows = await db.rows(
      '''
      UPDATE payments SET tried_at = @now::timestamptz
      WHERE id IN (
        SELECT id FROM payments
        WHERE status IN ('charging', 'refunding') AND provider = @provider
          AND (@booking::bigint IS NULL OR booking_id = @booking::bigint)
          AND (tried_at IS NULL
            OR tried_at <= @now::timestamptz - interval '1 minute')
        ORDER BY id LIMIT 100 FOR UPDATE SKIP LOCKED)
      RETURNING id, booking_id, key::text AS key, amount, status
      ''',
      {'now': clock(), 'provider': provider.name, 'booking': booking},
    );
    for (final row in rows) {
      final id = row['id'] as int;
      final Charge charge = (
        key: row['key'] as String,
        bookingId: row['booking_id'] as int,
        amount: row['amount'] as int,
      );
      try {
        if (row['status'] == 'charging') {
          final result = await provider.charge(charge).timeout(_timeout);
          if (result == ChargeResult.waiting) continue;
          await _charged(db, id, charge, isPaid: result == ChargeResult.paid);
        } else {
          await provider.refund(charge).timeout(_timeout);
          await _refunded(db, id, charge);
        }
      } catch (error) {
        // Прошло или нет, неизвестно: состояние прежнее, спросим ещё раз.
        stderr.writeln('Платёж $id: $error');
      }
    }
  }

  static const _timeout = Duration(seconds: 20);

  /// Деньги списаны и запись подтверждена: это один шаг.
  Future<void> _charged(
    Pool<void> db,
    int id,
    Charge charge, {
    required bool isPaid,
  }) => db.runTx((tx) async {
    final now = clock();
    // Порядок везде один: сначала запись, потом платёж.
    final booking = await tx.row(
      'SELECT status, starts_at FROM bookings WHERE id = @id FOR UPDATE',
      {'id': charge.bookingId},
    );
    final changed = await tx.row(
      '''
      UPDATE payments SET status = @status,
        paid_at = CASE WHEN @paid::boolean THEN @now::timestamptz END
      WHERE id = @id AND status = 'charging' RETURNING id
      ''',
      {
        'id': id,
        'status': isPaid ? 'paid' : 'failed',
        'paid': isPaid,
        'now': now,
      },
    );
    // Другой вызов успел раньше.
    if (changed == null) return;
    await logBooking(
      tx,
      charge.bookingId,
      isPaid ? 'travel_paid' : 'travel_failed',
      'system',
      now,
    );
    if (!isPaid) return;
    if (booking!['status'] == 'pending' &&
        now.isBefore(booking['starts_at'] as DateTime)) {
      await tx.rows("UPDATE bookings SET status = 'accepted' WHERE id = @id", {
        'id': charge.bookingId,
      });
      await logBooking(tx, charge.bookingId, 'accepted', 'system', now);
    } else {
      // Провайдер ответил, когда заявка уже закрылась.
      await movePayment(tx, charge.bookingId, 'refunding', now);
    }
  });

  Future<void> _refunded(Pool<void> db, int id, Charge charge) => db.runTx((
    tx,
  ) async {
    final now = clock();
    final changed = await tx.row(
      '''
          UPDATE payments SET status = 'refunded', settled_at = @now::timestamptz
          WHERE id = @id AND status = 'refunding' RETURNING id
          ''',
      {'id': id, 'now': now},
    );
    if (changed == null) return;
    await logBooking(tx, charge.bookingId, 'travel_refunded', 'system', now);
  });
}

/// Что будет со списанной платой: `released`, `refunding` или `disputed`.
/// false, если списанной платы нет или её судьба уже решена.
Future<bool> movePayment(
  Session tx,
  int booking,
  String status,
  DateTime now,
) async {
  final moved = await tx.row(
    '''
    UPDATE payments SET status = @status, tried_at = NULL,
      settled_at = CASE WHEN @status = 'released' THEN @now::timestamptz END
    WHERE booking_id = @id AND status = 'paid' RETURNING id
    ''',
    {'id': booking, 'status': status, 'now': now},
  );
  if (moved == null) return false;
  await logBooking(tx, booking, 'travel_$status', 'system', now);
  return true;
}

/// Журнал записи, только дописывается.
Future<void> logBooking(
  Session tx,
  int id,
  String kind,
  String actor,
  DateTime at,
) => tx.rows(
  'INSERT INTO booking_events (booking_id, kind, actor, at) '
  'VALUES (@id, @kind, @actor, @at::timestamptz)',
  {'id': id, 'kind': kind, 'actor': actor, 'at': at},
);
