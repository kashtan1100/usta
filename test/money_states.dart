import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/l10n/booking_labels.dart';
import 'package:usta/l10n/translations.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/booking/price_form.dart';
import 'package:usta/screens/booking/ask_change_form.dart';
import 'package:usta/screens/bookings/bookings_screen.dart';
import 'package:usta/screens/dispute/dispute_screen.dart';
import 'package:usta/screens/estimate/estimate_screen.dart';
import 'package:usta/screens/estimate/estimate_times_screen.dart';
import 'package:usta/screens/income/income_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

/// Открывает все экраны и окна про деньги за работу во всех состояниях.
/// Приложение уже запущено, мастер вошёл.
Future<void> checkMoneyScreens(WidgetTester tester, FakeServer server) async {
  addMoneyStates(server, toMe: true);
  addMoneyStates(server, toMe: false);
  server.earnings = incomeJson();
  await bookings.load();
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  final t = Translations.of(navigator.context);
  Future<void> check(String reason) async {
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: reason);
  }

  Future<void> close() async {
    navigator.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
  }

  for (final booking in bookings.list!) {
    final name =
        '${booking.id}, ${booking.toMe ? 'мастер' : 'клиент'}, '
        '${booking.status.name}';
    t
      ..bookingNote(booking)
      ..bookingHints(booking);
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => BookingScreen(booking)),
    );
    await check('запись $name');
    await close();
  }
  final list = bookings.list!;
  Booking first(BookingAction action, {bool toMe = true}) =>
      list.firstWhere((booking) => booking.toMe == toMe && booking.can(action));
  final extra = first(BookingAction.extra);
  for (final screen in <Widget>[
    BookingsScreen(onFindMaster: () {}),
    EstimateScreen(first(BookingAction.estimate)),
    EstimateScreen(extra),
    EstimateTimesScreen(
      extra,
      initial: {
        FakeServer.day(1): const [9, 12],
      },
      minutes: 60,
      maxMinutes: 200 * 60,
    ),
    DisputeScreen.work(first(BookingAction.workProblem, toMe: false)),
    const IncomeScreen(),
  ]) {
    navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    await check('$screen');
    // Ошибки в полях тоже должны поместиться.
    final button = find.descendant(
      of: find.byType(AppBottomBar),
      matching: find.byType(AppButton),
    );
    if (screen is EstimateScreen || screen is DisputeScreen) {
      await tester.tap(button.last);
      await check('$screen, ошибки');
    }
    await close();
  }
  // Времени не хватает: предложить другое.
  server.estimateSuggested = [
    {
      'day': '2027-01-06',
      'hours': [9, 12],
    },
  ];
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => EstimateScreen(first(BookingAction.estimate)),
    ),
  );
  await check('смета, время занято');
  await close();
  server.estimateSuggested = [];
  for (final open in [
    () => showPriceForm(
      navigator.context,
      first(BookingAction.workOwn, toMe: false),
    ),
    () => showPriceForm(
      navigator.context,
      first(BookingAction.workOffer, toMe: false),
    ),
    () => showPriceForm(navigator.context, first(BookingAction.workOffer)),
    () {
      final booking = first(BookingAction.estimateChange, toMe: false);
      return showAskChange(
        navigator.context,
        booking,
        booking.estimates!.open!,
      );
    },
  ]) {
    open();
    await check('панель');
    final button = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(AppButton),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await check('панель, ошибки');
    await close();
  }
}

/// Добавляет записи во всех состояниях денег за работу: смета, дополнение,
/// счёт, приёмка и проблема. Для тестов, которые смотрят, что всё поместилось.
void addMoneyStates(FakeServer server, {required bool toMe}) {
  String at(int hours) =>
      DateTime.now().toUtc().add(Duration(hours: hours)).toIso8601String();
  Map<String, dynamic> travel(String payment) =>
      FakeServer.travelJson(offers: [50000], agreed: true, payment: payment);

  void add(
    String status,
    Map<String, dynamic> body, {
    List<String> mine = const [],
    List<String> theirs = const [],
  }) => server.addBooking(
    toMe: toMe,
    status: status,
    actions: toMe ? theirs : mine,
    body: {'travel': travel('released'), ...body},
  );

  Map<String, dynamic> item({
    int id = 1,
    int number = 0,
    int version = 1,
    String status = 'offered',
    String? answer,
    String? payment,
    bool timeOk = true,
    int? hourPrice = 80000,
  }) => FakeServer.estimateItem(
    id: id,
    number: number,
    version: version,
    status: status,
    answer: answer,
    payment: payment,
    timeOk: timeOk,
    hourPrice: hourPrice,
    labor: 12400000,
    materials: 1150000,
    works: const ['Заменить смеситель', 'Проверить трубы под раковиной'],
    note: 'Плитку не трогаем',
    toMe: toMe,
  );

  const answer = ['estimate-accept', 'estimate-change', 'estimate-decline'];
  void estimate(
    List<Map<String, dynamic>> items, {
    List<String> mine = const ['finish', ...answer],
    List<String> theirs = const ['finish', 'estimate'],
    Map<String, dynamic> more = const {},
    Map<String, dynamic>? bill,
  }) => add(
    'working',
    {
      'estimate': {...FakeServer.estimateJson(items, toMe: toMe), ...more},
      'bill': ?bill,
    },
    mine: mine,
    theirs: theirs,
  );

  Map<String, dynamic> paid(String status, {String? problem}) =>
      FakeServer.billJson(
        payment: status,
        amount: 13550000,
        toMe: toMe,
        problem: problem,
      );

  // Код до прихода: проезд оплачен и без оплаты.
  for (final payment in ['paid', null]) {
    server.addBooking(
      toMe: toMe,
      status: 'accepted',
      actions: [if (toMe) 'arrive' else 'cancel'],
      body: {
        if (!toMe) 'arrivalCode': FakeServer.arrivalCode,
        'travel': payment == null ? null : travel(payment),
      },
    );
  }

  add('working', const {}, mine: ['finish'], theirs: ['finish', 'estimate']);
  estimate([item()]);
  estimate([item(payment: 'failed')]);
  estimate(
    [item(payment: 'charging')],
    mine: const [],
    theirs: const [],
  );
  estimate([item(timeOk: false)]);
  estimate(
    [item(status: 'change', answer: 'Без замены труб, пожалуйста, это дорого')],
    mine: const ['finish', 'estimate-accept', 'estimate-decline'],
  );
  estimate([
    item(status: 'replaced'),
    item(id: 2, version: 2, hourPrice: null),
  ]);
  final agreed = item(status: 'approved', payment: 'paid');
  const work = ['finish', 'work-problem'];
  const more = ['finish', 'extra'];
  estimate([agreed], mine: work, theirs: more, bill: paid('paid'));
  estimate(
    [agreed],
    mine: work,
    theirs: more,
    bill: paid('paid'),
    more: {'unfinished': true, 'stopsAt': at(20)},
  );
  estimate(
    [agreed, item(id: 2, number: 1)],
    mine: [...work, ...answer],
    theirs: more,
    bill: paid('paid'),
  );
  estimate(
    [
      agreed,
      item(id: 2, number: 1, status: 'declined'),
      item(id: 3, number: 2, status: 'expired'),
    ],
    mine: work,
    theirs: more,
    bill: paid('disputed', problem: 'Кран снова течёт'),
  );

  void done(
    Map<String, dynamic> bill, {
    List<String> mine = const [],
    List<String> theirs = const [],
    Map<String, dynamic>? acceptance,
  }) => add(
    'done',
    {'bill': bill, 'acceptance': ?acceptance},
    mine: mine,
    theirs: theirs,
  );

  done(
    paid('paid'),
    acceptance: {
      'state': 'waiting',
      'acceptBy': at(24),
      'at': null,
      'by': null,
    },
    mine: ['accept-work', 'work-problem'],
  );
  done(
    paid('released'),
    acceptance: {
      'state': 'accepted',
      'acceptBy': null,
      'at': at(-1),
      'by': 'server',
    },
    mine: ['review'],
  );
  for (final status in ['disputed', 'refunding', 'refunded', 'charging']) {
    done(paid(status, problem: 'Кран снова течёт'));
  }
  // Без сметы: цены нет, назвал мастер, предложил клиент, не прошло.
  done(
    FakeServer.billJson(),
    mine: ['work-pay', 'work-own'],
    theirs: ['work-offer'],
  );
  for (final overdue in [false, true]) {
    done(
      FakeServer.billJson(offers: [('master', 2500000)], overdue: overdue),
      mine: ['work-pay', 'work-offer'],
      theirs: ['work-offer'],
    );
  }
  done(
    FakeServer.billJson(offers: [('master', 2500000), ('client', 2000000)]),
    theirs: ['work-accept', 'work-offer'],
  );
  done(
    FakeServer.billJson(
      offers: [('master', 2500000)],
      payment: 'failed',
      toMe: toMe,
    ),
    mine: ['work-pay', 'work-offer'],
    theirs: ['work-offer'],
  );
  add('closed', const {'closedReason': 'estimateDeclined'});
}

/// Доход, в котором есть все состояния.
Map<String, dynamic> incomeJson() {
  Map<String, dynamic> payment(String status, int amount) => {
    'status': status,
    'amount': amount,
    'labor': amount,
    'materials': 0,
    'returned': status == 'refunded' ? amount : 0,
    'paidAt': DateTime.now().toUtc().toIso8601String(),
    'isTest': true,
    'fee': status == 'refunded' ? 0 : amount ~/ 100,
    'payout': status == 'refunded' ? 0 : amount - amount ~/ 100,
  };
  Map<String, dynamic> sum(int labor) => {
    'amount': labor + 1150000 + 50000,
    'labor': labor,
    'materials': 1150000,
    'travel': 50000,
    'fee': labor ~/ 100 + 500,
    'payout': labor + 1200000 - labor ~/ 100 - 500,
  };
  return {
    'earned': sum(12400000),
    'waiting': sum(800000),
    'feeBps': 100,
    'canWithdraw': false,
    'items': [
      for (final (index, (status, reason)) in const [
        ('released', null),
        ('refunded', null),
        ('paid', 'visit'),
        ('disputed', 'dispute'),
        ('paid', 'working'),
        ('paid', 'acceptance'),
        ('disputed', 'problem'),
      ].indexed)
        {
          'bookingId': index + 1,
          'status': 'done',
          'startsAt': DateTime.now().toUtc().toIso8601String(),
          'clientName': index == 0 ? '' : 'Абдурахмон Мирзаахмедов',
          'task': 'Течёт кран',
          'travel': reason == 'visit' ? payment(status, 50000) : null,
          'work': reason == 'visit' ? null : payment(status, 12400000),
          'waiting': reason == null
              ? null
              : {
                  'reason': reason,
                  'until': reason == 'acceptance'
                      ? DateTime.now()
                            .toUtc()
                            .add(const Duration(hours: 24))
                            .toIso8601String()
                      : null,
                },
        },
    ],
    'next': null,
  };
}
