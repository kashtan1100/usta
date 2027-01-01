import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/json.dart';
import 'package:usta/data/money.dart';
import 'package:usta/l10n/error_labels.dart';
import 'package:usta/l10n/translations.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/earnings.dart';
import 'package:usta/models/nearby.dart';
import 'package:usta/models/payment.dart';
import 'package:usta/models/reliability.dart';

import 'fake_server.dart';

/// Оплата работы, надёжность и заработок: разбор ответов сервера.
/// Экранов здесь нет.
void main() {
  late FakeServer server;
  setUp(() async {
    server = await FakeServer.install();
    await server.signIn();
  });

  Future<Booking> load(Map<String, dynamic> json) async {
    await bookings.load();
    return bookings.byId(json['id'] as int)!;
  }

  test('клиент вводит сумму сам, платит, и можно оставить отзыв', () async {
    final booking = await load(
      server.addBooking(status: 'done', actions: ['work-pay']),
    );
    expect(booking.bill!.price, isNull);
    expect(booking.bill!.masterTurn, isNull);
    expect(booking.can(BookingAction.workPay), true);
    final paid = await bookings.workPay(booking, 300000);
    expect(server.bodies.last, {'price': 300000, 'agreeToPay': true});
    expect(paid.bill!.payment!.status, PaymentStatus.released);
    expect(paid.bill!.payment!.fee, isNull);
    expect(paid.can(BookingAction.review), true);
  });

  test('цена мастера, своя сумма и проблема', () async {
    final booking = await load(
      server.addBooking(
        status: 'working',
        actions: ['finish', 'work-offer', 'work-pay'],
        body: {
          'bill': FakeServer.billJson(
            offers: [('master', 500000)],
            overdue: true,
          ),
        },
      ),
    );
    expect((booking.bill!.price, booking.bill!.byMaster), (500000, true));
    expect((booking.bill!.masterTurn, booking.bill!.isOverdue), (false, true));
    final answered = await bookings.workOffer(booking, 400000);
    expect(server.bodies.last, {'price': 400000, 'agreeToPay': true});
    expect(answered.bill!.masterTurn, true);
    final paid = await bookings.workPay(answered, 400000);
    expect(paid.can(BookingAction.workProblem), true);
    final problem = await bookings.workProblem(paid, 'Ушёл');
    expect(problem.bill!.problem!.reason, 'Ушёл');
    expect(problem.bill!.payment!.status, PaymentStatus.disputed);
  });

  test('мастер соглашается и видит комиссию, отказ говорит цену', () async {
    final booking = await load(
      server.addBooking(
        toMe: true,
        status: 'done',
        actions: ['work-offer', 'work-accept'],
        body: {
          'bill': FakeServer.billJson(
            offers: [('master', 500000), ('client', 400000)],
          ),
        },
      ),
    );
    final paid = await bookings.workAccept(booking);
    expect(server.bodies.last, {'price': 400000});
    expect(paid.bill!.accepted, true);
    expect(paid.bill!.payment!.fee, 4000);
    expect(paid.bill!.payment!.payout, 396000);

    final waiting = await load(
      server.addBooking(
        toMe: true,
        body: {
          'declineCost': 0.5,
          'declineLevel': 'paused',
          'declinePauseDays': 7,
          'silence': {
            'result': 'expired',
            'cost': 1,
            'level': 'paused',
            'pauseDays': 7,
          },
        },
      ),
    );
    expect(waiting.decline!.cost, 0.5);
    expect(waiting.decline!.level, ReliabilityLevel.paused);
    expect(waiting.decline!.pauseDays, 7);
    expect(waiting.silence!.result, SilenceResult.expired);
    expect(waiting.silence!.cost.cost, 1);
    expect(waiting.silence!.cost.pauseDays, 7);
  });

  test('незнакомое с нового сервера список не роняет', () async {
    server
      ..addBooking(status: 'teleported')
      ..addBooking(
        status: 'done',
        actions: ['work-pay', 'work-dance'],
        body: {
          'bill': {
            ...FakeServer.billJson(offers: [('master', 500000)]),
            'payment': {'status': 'lost', 'amount': 1, 'isTest': true},
            'tips': 5,
          },
        },
      )
      ..addBooking(toMe: true, body: {'declineLevel': 'banned'});
    await bookings.load();
    expect(bookings.error, isNull);
    expect(bookings.list, hasLength(2));
    final done = bookings.byId(2)!;
    expect(done.actions, {BookingAction.workPay});
    expect(done.bill!.payment, isNull);
    expect(bookings.byId(3)!.decline!.level, ReliabilityLevel.ok);
    // Ответ прежнего сервера, где этих полей ещё не было.
    final old = server.addBooking()
      ..removeWhere(
        (key, _) =>
            key == 'bill' || key == 'silence' || key.startsWith('decline'),
      );
    expect(bookingFromJson(old).bill, isNull);
    expect(bookingFromJson(old).silence, isNull);
  });

  test('надёжность и заработок', () async {
    server.reliability = {
      ...server.reliability,
      'level': 'lowered',
      'points': 3.5,
      'next': {'level': 'paused', 'declines': 2},
      'items': [
        {
          'bookingId': 7,
          'kind': 'declined_far',
          'points': 0.5,
          'counted': false,
          'reason': 'sameClient',
          'at': '2027-01-04T05:00:00Z',
          'startsAt': '2027-01-05T05:00:00Z',
          'clientName': '',
          'task': 'Кран',
        },
        {'kind': 'new_kind'},
      ],
    };
    final reliability = await loadReliability();
    expect(reliability.level, ReliabilityLevel.lowered);
    expect(reliability.points, 3.5);
    expect(
      (reliability.nextLevel, reliability.declinesLeft),
      (ReliabilityLevel.paused, 2),
    );
    expect(reliability.events.single.sameClient, true);

    server.earnings = {
      ...server.earnings,
      'earned': {'amount': 300000, 'fee': 3000, 'payout': 297000},
      'items': [
        {
          'bookingId': 7,
          'startsAt': '2027-01-05T05:00:00Z',
          'clientName': 'Нигора',
          'task': 'Кран',
          'travel': null,
          'work': {
            'status': 'released',
            'amount': 300000,
            'fee': 3000,
            'payout': 297000,
            'isTest': true,
          },
        },
      ],
    };
    Earnings? total;
    final page = await loadEarnings(null, onTotal: (value) => total = value);
    expect(total!.earned.payout, 297000);
    expect((total!.feeBps, total!.canWithdraw), (100, false));
    expect(page.items.single.work!.fee, 3000);
  });

  test('кто отказывает, ниже даже того, кто далеко', () async {
    const here = LatLng(41.28, 69.2);
    server.masters[0].addAll({'paused': true, 'listGroup': 2});
    server.masters[1]['listGroup'] = 1;
    for (final (index, master) in server.masters.indexed) {
      master['point'] = {'lat': 41.28 + index * 0.1, 'lng': 69.2};
    }
    await catalog.load();
    final sorted = sortNearby(catalogMasters, here);
    expect(sorted.last.isPaused, true);
    expect(
      [for (final master in sorted.skip(sorted.length - 2)) master.listGroup],
      [1, 2],
    );
    expect(sorted.first.listGroup, 0);
    expect(sorted.first.acceptsOf10, 9);
  });

  test('отказ на новую заявку объясняет, что мешает', () async {
    await initializeDateFormatting('ru');
    final t = Translations(
      const Locale('ru'),
      jsonDecode(File('design/locales/ru.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await catalog.load();
    Future<ApiException> create() async {
      try {
        await bookings.create(
          master: catalogMasters.first,
          day: FakeServer.day(1),
          hour: 9,
          task: 'Кран',
          address: 'Чиланзар',
        );
      } on ApiException catch (error) {
        return error;
      }
      throw StateError('заявка прошла');
    }

    final until = DateTime.now().toUtc().add(const Duration(days: 3));
    server.blockBooking = (
      error: 'masterPaused',
      details: {'until': until.toIso8601String()},
    );
    final paused = await create();
    expect(paused.until, until);
    expect(t.error(paused), contains('Записаться можно с'));
    server.blockBooking = (error: 'unpaidWork', details: {'bookingId': 7});
    final unpaid = await create();
    expect(unpaid.bookingId, 7);
    expect(t.error(unpaid), startsWith('Сначала оплатите'));
    expect(
      t.error(const ApiException('workPrice', min: 10000, max: 1000000)),
      contains('до'),
    );
  });
}
