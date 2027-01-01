import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/money.dart';
import 'package:usta/l10n/booking_labels.dart';
import 'package:usta/l10n/translations.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/bookings/bookings_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/order/order_screen.dart';
import 'package:usta/screens/profile/profile_screen.dart';
import 'package:usta/screens/reliability/reliability_screen.dart';
import 'package:usta/screens/search/search_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/widgets/decline_form.dart';

import 'fake_server.dart';

/// Ответ `/me/reliability` на этом уровне, со всеми видами событий.
Map<String, dynamic> reliabilityJson(FakeServer server, String level) => {
  ...server.reliability,
  'level': level,
  'points': {'ok': 1, 'warning': 2, 'lowered': 3.5, 'paused': 5}[level],
  'percent': 40,
  'pausedUntil': level == 'paused'
      ? FakeServer.day(3).toUtc().toIso8601String()
      : null,
  'next': switch (level) {
    'ok' => {'level': 'warning', 'declines': 2},
    'warning' => {'level': 'lowered', 'declines': 1},
    'lowered' => {'level': 'paused', 'declines': 5},
    _ => null,
  },
  'acceptsOf10': level == 'ok' ? null : 6,
  'items': [
    for (final (index, (kind, points, reason)) in [
      ('declined', 1, null),
      ('declined_far', 0.5, null),
      ('silent', 1, 'sameClient'),
      ('no_show', 2, 'beforePause'),
    ].indexed)
      {
        'bookingId': 1,
        'kind': kind,
        'at': FakeServer.day(-index - 1).toUtc().toIso8601String(),
        'points': points,
        'counted': reason == null,
        'reason': reason,
        'startsAt': FakeServer.day(2).toUtc().toIso8601String(),
        'clientName': index == 1 ? '' : 'Нигора Абдурахмонова',
        'task': 'Заменить смеситель на кухне',
      },
  ],
};

/// Чем кончится ответ: то, что сервер кладёт в заявку мастера.
Map<String, dynamic> answerJson(
  String level, {
  num cost = 1,
  String silence = 'accepted',
}) {
  final pause = level == 'paused' && cost > 0 ? 7 : null;
  return {
    'declineCost': cost,
    'declineLevel': level,
    'declinePauseDays': pause,
    'silence': {
      'result': silence,
      'cost': silence == 'accepted' ? 0 : cost,
      'level': level,
      'pauseDays': silence == 'accepted' ? null : pause,
    },
  };
}

/// Открывает всё про надёжность, у мастера и у клиента, на всех уровнях.
/// Приложение уже запущено, мастер вошёл.
Future<void> checkReliabilityScreens(
  WidgetTester tester,
  FakeServer server,
) async {
  const levels = ['ok', 'warning', 'lowered', 'paused'];
  for (final level in levels) {
    server
      ..addBooking(toMe: true, body: answerJson(level))
      ..addBooking(
        toMe: true,
        actions: ['accept', 'offer', 'decline'],
        body: {
          ...answerJson(level, cost: 0.5, silence: 'expired'),
          'travel': FakeServer.travelJson(offers: []),
          'spares': server.sparesJson([(2, 9), (3, 15)]),
        },
      )
      ..addMoving(
        toMe: true,
        turn: 'master',
        reason: 'schedule',
        body: answerJson(level, silence: 'clientChooses'),
      );
  }
  server
    ..addMoving(
      toMe: true,
      turn: 'master',
      body: answerJson('paused', cost: 0, silence: 'clientChooses'),
    )
    ..addBooking(
      toMe: true,
      status: 'expired',
      days: -1,
      body: {'travel': FakeServer.travelJson(offers: [])},
    )
    ..addBooking(
      toMe: true,
      status: 'expired',
      days: -1,
      body: {
        'travel': FakeServer.travelJson(offers: [50000]),
      },
    )
    ..addBooking(status: 'done', days: -3);
  await bookings.load();
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  final t = Translations.of(navigator.context);
  Future<void> close() async {
    navigator.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
  }

  Future<void> check(Widget screen, String reason) async {
    navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$screen, $reason');
    await close();
  }

  for (final level in levels) {
    server.reliability = reliabilityJson(server, level);
    await reliability.load();
    await check(const ReliabilityScreen(), level);
    await check(const ProfileScreen(), level);
  }
  await check(BookingsScreen(onFindMaster: () {}), 'пауза');
  for (final booking in bookings.list!.where((booking) => booking.toMe)) {
    t
      ..bookingNote(booking)
      ..bookingHints(booking);
    await check(BookingScreen(booking), '${booking.id}');
    if (!booking.can(BookingAction.decline)) continue;
    showDeclineForm(navigator.context, booking).ignore();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'отказ ${booking.id}');
    await close();
  }

  // Клиент: мастер на паузе.
  server
    ..masters.first.addAll({'paused': true, 'listGroup': 2, 'acceptsOf10': 3})
    ..pausedUntil = DateTime.now().add(const Duration(days: 3));
  await catalog.load();
  final master = catalog.masters!.firstWhere((master) => master.isPaused);
  for (final screen in [
    const SearchScreen(),
    MasterScreen(master: master),
    WorkScreen(master: master, work: master.works.first),
    OrderScreen(master: master),
    BookingScreen(bookings.list!.firstWhere((booking) => !booking.toMe)),
  ]) {
    await check(screen, 'мастер на паузе');
  }
}
