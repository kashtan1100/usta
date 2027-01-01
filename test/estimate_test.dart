import 'package:flutter_test/flutter_test.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/json.dart';
import 'package:usta/data/money.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/earnings.dart';
import 'package:usta/models/estimate.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/payment.dart';
import 'package:usta/models/trade.dart';

import 'fake_server.dart';

/// Смета, дополнения, приёмка: запросы и разбор ответов сервера.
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

  const form = EstimateForm(
    isHourly: true,
    minutes: 300,
    hourPrice: 80000,
    materials: 150000,
    works: ['Заменить смеситель'],
  );

  Future<Booking> atWork({
    bool toMe = false,
    List<String> actions = const [],
    List<Map<String, dynamic>> items = const [],
  }) => load(
    server.addBooking(
      toMe: toMe,
      status: 'working',
      actions: ['finish', ...actions],
      body: {
        if (items.isNotEmpty)
          'estimate': FakeServer.estimateJson(items, toMe: toMe),
      },
    ),
  );

  test('мастер считает смету, выбирает окна и отправляет', () async {
    final day = FakeServer.day(1);
    server.estimateSuggested = [
      {
        'day': '2027-01-06',
        'hours': [9, 12],
      },
    ];
    final booking = await atWork(toMe: true, actions: ['estimate']);
    final quote = await bookings.quoteEstimate(booking, form);
    expect((quote.total, quote.fee, quote.payout), (550000, 4000, 546000));
    expect(quote.isTimeOk, false);
    expect(quote.suggested.values.single, [9, 12]);
    await expectLater(
      bookings.sendEstimate(booking, form),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'timeBusy')),
    );
    final sent = await bookings.sendEstimate(
      booking,
      EstimateForm(
        isHourly: false,
        minutes: 300,
        labor: 500000,
        works: const ['Плитка'],
        times: {
          day: const [9, 12],
        },
      ),
    );
    expect(server.bodies.last, {
      'pricing': 'fixed',
      'minutes': 300,
      'labor': 500000,
      'materials': 0,
      'works': ['Плитка'],
      'note': '',
      'times': [
        {
          'day': day.toIso8601String().substring(0, 10),
          'hours': [9, 12],
        },
      ],
    });
    final estimates = sent.estimates!;
    expect(estimates.masterTurn, false);
    expect(estimates.limits!.hourPrice, 80000);
    expect(estimates.open!.isHourly, false);
    expect(estimates.open!.payout, 495000);
    server.estimateSuggested = [];
    // Поправил: прошлая версия осталась в истории.
    final changed = await bookings.sendEstimate(sent, form);
    expect(changed.estimates!.main!.version, 2);
    expect(changed.estimates!.history.single.status, EstimateStatus.replaced);
  });

  test(
    'клиент соглашается на версию и сумму, потом принимает работу',
    () async {
      final booking = await atWork(
        actions: ['estimate-accept', 'estimate-change', 'estimate-decline'],
        items: [FakeServer.estimateItem()],
      );
      final open = booking.estimates!.open!;
      expect((open.total, open.fee, open.isTimeOk), (550000, null, true));
      server.failPayment = true;
      final failed = await bookings.acceptEstimate(booking, open);
      expect(server.bodies.last, {
        'estimateId': 1,
        'total': 550000,
        'agreeToPay': true,
      });
      expect(failed.estimates!.open!.payment!.status, PaymentStatus.failed);
      expect(failed.can(BookingAction.estimateAccept), true);

      server.failPayment = false;
      final paid = await bookings.acceptEstimate(failed, open);
      expect(paid.estimates!.main!.status, EstimateStatus.approved);
      expect(paid.estimates!.agreed!.total, 550000);
      expect(paid.bill!.payment!.materials, 150000);
      expect(paid.can(BookingAction.workProblem), true);

      final done = await load(
        server.addBooking(
          status: 'done',
          actions: ['accept-work', 'work-problem'],
          body: {
            'bill': FakeServer.billJson(payment: 'paid', amount: 550000),
            'acceptance': {
              'state': 'waiting',
              'acceptBy': '2027-01-06T05:00:00Z',
              'at': null,
              'by': null,
            },
          },
        ),
      );
      expect(done.acceptance!.acceptBy, DateTime.utc(2027, 1, 6, 5));
      final accepted = await bookings.acceptWork(done);
      expect(accepted.acceptance!.state, AcceptanceState.accepted);
      expect(accepted.acceptance!.isAuto, false);
      expect(accepted.can(BookingAction.review), true);
    },
  );

  test('просит изменить, отказывается, и запись закрывается', () async {
    final booking = await atWork(
      actions: ['estimate-change', 'estimate-decline'],
      items: [FakeServer.estimateItem()],
    );
    final open = booking.estimates!.open!;
    final asked = await bookings.changeEstimate(booking, open, 'Дорого');
    expect(asked.estimates!.masterTurn, true);
    expect(asked.estimates!.open!.answer, 'Дорого');
    final declined = await bookings.declineEstimate(asked, open);
    expect(declined.status, BookingStatus.closed);
    expect(declined.closedReason, ClosedReason.estimateDeclined);
  });

  test('дополнение отдельно от сметы', () async {
    final booking = await atWork(
      toMe: true,
      actions: ['extra'],
      items: [
        FakeServer.estimateItem(
          status: 'approved',
          payment: 'paid',
          toMe: true,
        ),
      ],
    );
    final sent = await bookings.sendEstimate(booking, form);
    expect(server.requests.last, endsWith('/extra'));
    expect(sent.estimates!.main!.status, EstimateStatus.approved);
    expect(sent.estimates!.extras.single.isMain, false);
    expect(sent.estimates!.open, sent.estimates!.extras.single);
  });

  test('клиент платит свою сумму, когда мастер её не назвал', () async {
    final booking = await load(
      server.addBooking(status: 'done', actions: ['work-pay', 'work-own']),
    );
    expect(booking.can(BookingAction.workOwn), true);
    final paid = await bookings.workOwn(booking, 300000);
    expect(server.requests.last, endsWith('/work-own'));
    expect(paid.bill!.payment!.labor, 300000);
  });

  test('незнакомое и ответ прежнего сервера список не роняют', () async {
    final unknown = server.addBooking(
      status: 'working',
      body: {
        'estimate': FakeServer.estimateJson([
          FakeServer.estimateItem(status: 'frozen'),
        ]),
        'acceptance': {'state': 'later'},
        'closedReason': 'moon',
      },
    );
    final booking = await load(unknown);
    expect(booking.estimates!.main, isNull);
    expect(booking.acceptance, isNull);
    expect(booking.closedReason, isNull);
    final old = unknown
      ..removeWhere(
        (key, _) =>
            const {'estimate', 'acceptance', 'closedReason'}.contains(key),
      )
      ..['bill'] = (FakeServer.billJson(payment: 'paid', amount: 1)
        ..remove('materials')
        ..['problem'] = {'reason': 'Ушёл', 'winner': 'both'}
        ..['payment'] = {'status': 'paid', 'amount': 1, 'isTest': true});
    final parsed = bookingFromJson(old);
    expect(parsed.estimates, isNull);
    expect((parsed.bill!.materials, parsed.bill!.payment!.labor), (0, 0));
    expect(parsed.bill!.problem!.isShared, true);
    expect(parsed.bill!.problem!.masterWon, isNull);
  });

  test('заработок: из чего сложился и чего ждёт', () async {
    server.earnings = {
      ...server.earnings,
      'waiting': {
        'amount': 620000,
        'labor': 400000,
        'materials': 150000,
        'travel': 70000,
        'fee': 4700,
        'payout': 615300,
      },
      'items': [
        for (final reason in ['acceptance', 'eclipse'])
          {
            'bookingId': 7,
            'startsAt': '2027-01-05T05:00:00Z',
            'clientName': 'Нигора',
            'task': 'Кран',
            'travel': null,
            'work': null,
            'waiting': {'reason': reason, 'until': '2027-01-06T05:00:00Z'},
          },
      ],
    };
    Earnings? total;
    final page = await loadEarnings(null, onTotal: (value) => total = value);
    expect((total!.waiting.labor, total!.waiting.materials), (400000, 150000));
    expect(total!.waiting.travel, 70000);
    expect(page.items.first.wait, EarningWait.acceptance);
    expect(page.items.first.waitUntil, DateTime.utc(2027, 1, 6, 5));
    expect(page.items.last.wait, isNull);
  });

  test('цена за час сохраняется с анкетой', () async {
    const form = MasterForm(
      trades: {Trade.plumber},
      experience: Experience.from4to8,
      fullName: 'Иван Иванов',
      districts: 'Чиланзар',
      priceFrom: 50000,
    );
    await session.saveMasterForm(form.copyWith(hourPrice: () => 80000));
    expect(session.account!.masterForm!.hourPrice, 80000);
    expect(session.ownMaster!.hourPrice, 80000);
  });
}
