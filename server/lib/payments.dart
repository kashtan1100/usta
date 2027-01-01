import 'dart:io';

import 'package:postgres/postgres.dart';

import 'config.dart';
import 'db.dart';
import 'estimates.dart';
import 'moves.dart';
import 'schedule.dart';

/// Плата за проезд и за работу: списать, вернуть, отдать мастеру.
///
/// Состояния и порядок шагов описаны у таблицы `payments` в миграциях 007, 008
/// и 012,
/// за порядком следит сама база. Данные карт сервер не принимает и не хранит:
/// их вводят только на странице провайдера.

/// За что платят. За проезд, за работу без сметы и за каждую смету
/// или дополнение списываем один раз.
enum PaymentKind { travel, work }

/// Одно списание. По [key] провайдер узнаёт повтор: сколько бы раз его
/// ни попросили, спишет и вернёт он один раз.
typedef Charge = ({String key, int bookingId, int? estimateId, int amount});

/// Сколько вернуть. По [key] провайдер узнаёт повтор возврата.
typedef Refund = ({String key, int amount});

/// Что ответил провайдер на списание.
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

  /// Вернуть всё списанное или часть.
  Future<void> refund(Charge charge, Refund refund);
}

/// Тестовая оплата: денег нет, всё сразу «прошло». Сумма, которая кончается
/// на 13, в первый раз не проходит, а со второго проходит: так видно экраны.
class TestPayments implements PaymentProvider {
  static const testName = 'test';

  final _refused = <(int, int?, int)>{};

  @override
  String get name => testName;

  @override
  Future<ChargeResult> charge(Charge charge) async =>
      charge.amount % 100 == 13 &&
          _refused.add((charge.bookingId, charge.estimateId, charge.amount))
      ? ChargeResult.failed
      : ChargeResult.paid;

  @override
  Future<void> refund(Charge charge, Refund refund) async {}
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
  /// и под её замком. Второй раз за то же самое не даст база. Комиссия
  /// записывается здесь и потом не меняется. С [materials] её нет.
  Future<void> begin(
    Session tx,
    int booking,
    int amount,
    DateTime now, {
    PaymentKind kind = PaymentKind.travel,
    int materials = 0,
    int? estimate,
  }) => tx.rows(
    'INSERT INTO payments (booking_id, kind, provider, amount, materials, '
    'estimate_id, fee, fee_bps, created_at) VALUES (@booking, @kind, '
    '@provider, @amount, @materials, @estimate, service_fee(@labor), '
    "setting('fee_bps'), @now::timestamptz)",
    {
      'materials': materials,
      'labor': amount - materials,
      'estimate': estimate,
      'kind': kind.name,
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
      RETURNING id, booking_id, estimate_id, kind, key::text AS key, amount,
        status, back_labor + back_materials AS back
      ''',
      {'now': clock(), 'provider': provider.name, 'booking': booking},
    );
    for (final row in rows) {
      final id = row['id'] as int;
      final kind = PaymentKind.values.byName(row['kind'] as String);
      final Charge charge = (
        key: row['key'] as String,
        bookingId: row['booking_id'] as int,
        estimateId: row['estimate_id'] as int?,
        amount: row['amount'] as int,
      );
      try {
        if (row['status'] == 'charging') {
          final result = await provider.charge(charge).timeout(_timeout);
          if (result == ChargeResult.waiting) continue;
          await _charged(
            db,
            id,
            kind,
            charge,
            isPaid: result == ChargeResult.paid,
          );
        } else {
          // Части, которые вернули раньше, ушли со своими ключами.
          final Refund refund = (
            key: charge.key,
            amount: charge.amount - (row['back'] as int),
          );
          await provider.refund(charge, refund).timeout(_timeout);
          await _refunded(db, id, kind, charge);
        }
      } catch (error) {
        // Прошло или нет, неизвестно: состояние прежнее, спросим ещё раз.
        stderr.writeln('Платёж $id: $error');
      }
    }
    await _refundParts(db, provider, booking);
  }

  /// Возвраты части платежа: решили, что клиенту полагается не всё.
  Future<void> _refundParts(
    Pool<void> db,
    PaymentProvider provider,
    int? booking,
  ) async {
    final rows = await db.rows(
      '''
      UPDATE refunds r SET tried_at = @now::timestamptz FROM payments p
      WHERE p.id = r.payment_id AND r.id IN (
        SELECT r.id FROM refunds r JOIN payments p ON p.id = r.payment_id
        WHERE r.status = 'refunding' AND p.provider = @provider
          AND (@booking::bigint IS NULL OR p.booking_id = @booking::bigint)
          AND (r.tried_at IS NULL
            OR r.tried_at <= @now::timestamptz - interval '1 minute')
        ORDER BY r.id LIMIT 100 FOR UPDATE OF r SKIP LOCKED)
      RETURNING r.id, r.key::text AS refund_key, r.amount AS refund_amount,
        p.booking_id, p.estimate_id, p.key::text AS key, p.amount, p.kind
      ''',
      {'now': clock(), 'provider': provider.name, 'booking': booking},
    );
    for (final row in rows) {
      final booking = row['booking_id'] as int;
      try {
        final Charge charge = (
          key: row['key'] as String,
          bookingId: booking,
          estimateId: row['estimate_id'] as int?,
          amount: row['amount'] as int,
        );
        final Refund refund = (
          key: row['refund_key'] as String,
          amount: row['refund_amount'] as int,
        );
        await provider.refund(charge, refund).timeout(_timeout);
        await db.runTx((tx) async {
          final now = clock();
          final changed = await tx.row(
            "UPDATE refunds SET status = 'refunded', "
            'settled_at = @now::timestamptz '
            "WHERE id = @id AND status = 'refunding' RETURNING id",
            {'id': row['id'], 'now': now},
          );
          if (changed == null) return;
          await logBooking(
            tx,
            booking,
            '${row['kind']}_part_refunded',
            'system',
            now,
          );
        });
      } catch (error) {
        stderr.writeln('Возврат ${row['id']}: $error');
      }
    }
  }

  static const _timeout = Duration(seconds: 20);

  /// Деньги списаны, и тем же шагом подтверждена запись, если платили
  /// за проезд, или смета, если платили за неё.
  Future<void> _charged(
    Pool<void> db,
    int id,
    PaymentKind kind,
    Charge charge, {
    required bool isPaid,
  }) => db.runTx((tx) async {
    final now = clock();
    final values = {'id': charge.bookingId};
    // Порядок везде один: мастер, записи, потом платёж.
    final master =
        (await tx.row(
              'SELECT master_id FROM bookings WHERE id = @id',
              values,
            ))!['master_id']
            as int;
    await lockMaster(tx, master, booking: charge.bookingId);
    final booking = await tx.row(
      'SELECT status, starts_at, finished_at FROM bookings WHERE id = @id',
      values,
    );
    final changed = await tx.row(
      '''
      UPDATE payments SET status = @status,
        paid_at = CASE WHEN @paid::boolean THEN @now::timestamptz END
      WHERE id = @id AND status = 'charging' RETURNING created_at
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
      '${kind.name}_${isPaid ? 'paid' : 'failed'}',
      'system',
      now,
    );
    if (!isPaid) {
      // Время держали, пока деньги были в пути. Теперь его снова видят все.
      if (kind == PaymentKind.travel) {
        await tx.rows(
          'UPDATE bookings SET holds = false WHERE id = @id AND holds',
          values,
        );
      }
      if (charge.estimateId case final estimate?) {
        await releaseWork(tx, estimate);
      }
      return;
    }
    final status = booking!['status'] as String;
    if (kind == PaymentKind.work) {
      final estimate = charge.estimateId;
      if (status == 'working') {
        // Работа ещё идёт: деньги ждут, пока клиент её примет.
        if (estimate != null) {
          await approveEstimate(tx, charge.bookingId, master, estimate, now);
        }
        return;
      }
      // Клиент платит за законченную работу: он её видел и этим принимает.
      // Начал платить раньше: так не бывает, но отдавать мастеру нельзя.
      final finished = booking['finished_at'] as DateTime?;
      final isAfter =
          finished == null ||
          !(changed['created_at'] as DateTime).isBefore(finished);
      if (status == 'done' && estimate == null && isAfter) {
        await acceptWork(tx, charge.bookingId, 'client', now);
      } else {
        await movePayment(tx, charge.bookingId, 'refunding', now, kind: kind);
      }
      return;
    }
    if (status == 'pending' && now.isBefore(booking['starts_at'] as DateTime)) {
      await tx.rows("UPDATE bookings SET status = 'accepted' WHERE id = @id", {
        'id': charge.bookingId,
      });
      await logBooking(tx, charge.bookingId, 'accepted', 'system', now);
      // Время теперь точно за ним: остальным подбираем другое.
      await refreshRequests(tx, master, await Settings.load(tx), now);
    } else {
      // Провайдер ответил, когда заявка уже закрылась.
      await movePayment(tx, charge.bookingId, 'refunding', now);
    }
  });

  /// Записывает, что деньги вернулись клиенту.
  Future<void> _refunded(
    Pool<void> db,
    int id,
    PaymentKind kind,
    Charge charge,
  ) => db.runTx((tx) async {
    final now = clock();
    final changed = await tx.row(
      '''
          UPDATE payments SET status = 'refunded', settled_at = @now::timestamptz
          WHERE id = @id AND status = 'refunding' RETURNING id
          ''',
      {'id': id, 'now': now},
    );
    if (changed == null) return;
    await logBooking(
      tx,
      charge.bookingId,
      '${kind.name}_refunded',
      'system',
      now,
    );
  });
}

/// Что будет со списанной платой: `released`, `refunding` или `disputed`.
/// false, если списанной платы нет или её судьба уже решена.
Future<bool> movePayment(
  Session tx,
  int booking,
  String status,
  DateTime now, {
  PaymentKind kind = PaymentKind.travel,
}) async {
  final moved = await tx.row(
    '''
    UPDATE payments SET status = @status, tried_at = NULL,
      settled_at = CASE WHEN @status = 'released' THEN @now::timestamptz END
    WHERE booking_id = @id AND kind = @kind AND status = 'paid' RETURNING id
    ''',
    {'id': booking, 'kind': kind.name, 'status': status, 'now': now},
  );
  if (moved == null) return false;
  await logBooking(tx, booking, '${kind.name}_$status', 'system', now);
  return true;
}

/// Работа принята: деньги за неё уходят мастеру. [by]: `client` или `auto`.
Future<void> acceptWork(Session tx, int booking, String by, DateTime at) async {
  await tx.rows(
    'UPDATE bookings SET work_accepted_at = @at::timestamptz, '
    'work_accepted_by = @by WHERE id = @id AND work_accepted_at IS NULL',
    {'id': booking, 'by': by, 'at': at},
  );
  final actor = by == 'client' ? by : 'system';
  await logBooking(tx, booking, 'work_accepted', actor, at);
  await movePayment(tx, booking, 'released', at, kind: PaymentKind.work);
}

/// Все попытки оплаты работы в записи `b`, по порядку: колонка `work_payments`.
const workPayments =
    '''
  (SELECT jsonb_agg(jsonb_build_object('estimateId', estimate_id,
    'status', status, 'amount', amount, 'labor', amount - materials,
    'materials', materials, 'returned', CASE WHEN status = 'released'
      THEN back_labor + back_materials ELSE 0 END,
    'fee', kept_fee, 'paidAt', paid_at, 'settledAt', settled_at,
    'isTest', provider = '${TestPayments.testName}') ORDER BY id)
    FROM payments WHERE booking_id = b.id AND kind = 'work') AS work_payments''';

/// Платежи за работу одной строкой, как будто платёж один: приложению,
/// которое о дополнениях не знает, этого хватает. Ничего не списали:
/// последняя попытка.
Row? sumPayments(List<Row> payments) {
  final paid = [
    for (final payment in payments)
      if (payment['paidAt'] != null) payment,
  ];
  if (paid.length < 2) return paid.firstOrNull ?? payments.lastOrNull;
  const order = [
    'disputed', 'paid', 'released', 'refunding', 'refunded', //
  ];
  final status = order.firstWhere(
    (status) => paid.any((payment) => payment['status'] == status),
  );
  bool isBack(Row payment) =>
      payment['status'] == 'refunding' || payment['status'] == 'refunded';
  // Один платёж вернули целиком, а другой остался мастеру: вернули часть.
  final isAllBack = paid.every(isBack);
  int sum(int Function(Row payment) value) =>
      paid.fold(0, (sum, payment) => sum + value(payment));
  return {
    ...paid.first,
    'estimateId': null,
    'status': status,
    for (final key in ['amount', 'labor', 'materials'])
      key: sum((payment) => payment[key] as int),
    'returned': sum(
      (payment) => isBack(payment) && !isAllBack
          ? payment['amount'] as int
          : payment['returned'] as int,
    ),
    'fee': sum((payment) => isBack(payment) ? 0 : payment['fee'] as int),
    'paidAt': paid.last['paidAt'],
    'settledAt': paid.last['settledAt'],
  };
}

/// Последняя попытка оплаты в записи `b`, колонка для запроса.
String lastPayment(PaymentKind kind) =>
    '''
  (SELECT jsonb_build_object('status', status, 'amount', amount, 'fee', kept_fee,
    'returned', CASE WHEN status = 'released' THEN back_labor ELSE 0 END,
    'paidAt', paid_at, 'settledAt', settled_at,
    'isTest', provider = '${TestPayments.testName}')
    FROM payments WHERE booking_id = b.id AND kind = '${kind.name}'
    ORDER BY id DESC LIMIT 1)''';

/// Платёж для приложения. Комиссию и сколько останется мастеру видит только
/// он сам. Деньги вернули: нет ни комиссии, ни заработка. Вернули часть:
/// `returned`, комиссия уже без неё.
Row? paymentJson(Row? payment, String side, [Row more = const {}]) {
  if (payment == null) return null;
  final amount = payment['amount'] as int;
  final isBack = const {
    'failed',
    'refunding',
    'refunded',
  }.contains(payment['status']);
  final fee = isBack ? 0 : payment['fee'] as int;
  return {
    for (final MapEntry(:key, :value) in payment.entries)
      if (key != 'fee' && key != 'estimateId') key: value,
    if (side == 'master') ...{
      'fee': fee,
      'payout': isBack ? 0 : amount - (payment['returned'] as int? ?? 0) - fee,
    },
    ...more,
  };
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
