import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/support.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/support.dart';
import 'package:usta/screens/blocked/blocked_screen.dart';
import 'package:usta/screens/support/new_ticket_screen.dart';
import 'package:usta/screens/support/support_screen.dart';
import 'package:usta/screens/support/ticket_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_photos.dart';
import 'fake_server.dart';

const _long =
    'Мастер приехал на два часа позже, поменял смеситель, а на следующий день '
    'всё снова потекло. Деньги уже списались, трубку он не берёт.';

/// Обращения во всех состояниях. О первой записи, если она есть.
void addTickets(FakeServer server) {
  final support = server.support;
  support.add(topic: 'app', text: 'Не открывается карта').state = 'closed';
  support.add(topic: 'account', text: 'Как поменять номер');
  final ticket = support.add(
    topic: 'noShow',
    text: _long,
    booking: server.bookings.firstOrNull,
    photos: [FakeServer.photoName(1)],
  );
  support.reply(ticket, _long, agent: 'Абдурахмон');
}

/// Все экраны поддержки, по одному на каждое состояние.
Future<List<Widget>> supportScreens(Booking booking) async {
  await support.load();
  return [
    const SupportScreen(),
    for (final ticket in support.list) TicketScreen(ticket),
    const NewTicketScreen(),
    NewTicketScreen(
      topic: SupportTopic.work,
      toMe: booking.toMe,
      booking: booking,
    ),
  ];
}

/// Открывает экраны поддержки и экран закрытого доступа.
Future<void> checkSupportScreens(WidgetTester tester) async {
  final server = await FakeServer.install();
  FakePhotos.install();
  await server.signIn();
  server.addBooking(status: 'accepted', body: const {'task': _long});
  await tester.pumpWidget(const UstaApp());
  await tester.pumpAndSettle();
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> show(Widget screen) async {
    navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$screen');
  }

  Future<void> close() async {
    navigator.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
  }

  await show(const SupportScreen());
  await close();
  addTickets(server);
  await bookings.load();
  for (final screen in await supportScreens(await bookings.find(1))) {
    await show(screen);
    if (screen is NewTicketScreen) {
      await tester.tap(find.widgetWithText(AppButton, 'Отправить'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'ошибка в форме');
    }
    await close();
  }

  server.me!['blocked'] = {
    'until': FakeServer.day(400).toIso8601String(),
    'reason': _long,
  };
  await session.refresh();
  await tester.pumpAndSettle();
  expect(find.byType(BlockedScreen), findsOneWidget);
  expect(tester.takeException(), isNull);
}
