import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/staff/staff.dart';
import 'package:usta/data/staff/staff_bookings.dart';
import 'package:usta/data/staff/staff_people.dart';
import 'package:usta/data/staff/staff_support.dart';
import 'package:usta/models/staff/staff_role.dart';
import 'package:usta/screens/staff/block_form.dart';
import 'package:usta/screens/staff/booking_view.dart';
import 'package:usta/screens/staff/bookings_screen.dart';
import 'package:usta/screens/staff/disputes_screen.dart';
import 'package:usta/screens/staff/log_screen.dart';
import 'package:usta/screens/staff/master_forms.dart';
import 'package:usta/screens/staff/money_forms.dart';
import 'package:usta/screens/staff/people_screen.dart';
import 'package:usta/screens/staff/person_view.dart';
import 'package:usta/screens/staff/staff_screen.dart';
import 'package:usta/screens/staff/team_form.dart';
import 'package:usta/screens/staff/team_screen.dart';
import 'package:usta/screens/staff/ticket_view.dart';
import 'package:usta/screens/staff/tickets_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';
import 'fake_staff.dart';

/// Все экраны и формы панели. Перед ними на сервере открывают и спор,
/// и проблему с работой, чтобы видны были все кнопки.
Future<List<Widget>> staffScreens(FakeServer server) async {
  // Вернуть можно, пока о работе не спорят.
  final refundable = await loadStaffBooking(FakeStaff.bookingId);
  server.staff
    ..openDispute()
    ..openProblem()
    ..otherRole = 'moderator';
  await staff.open();
  final booking = await loadStaffBooking(FakeStaff.bookingId);
  final client = await loadPerson(FakeStaff.clientId);
  final master = await loadPerson(FakeStaff.masterId);
  await staffSupport.take(await staffSupport.open(1));
  staffSupport.setNote(await staffSupport.open(1), isNote: true);
  server.staff.addMessage(1, FakeStaff.long, internal: true);
  server.staff.addMessage(1, FakeStaff.long);

  Widget form(Widget child) => AppPage(title: 'Форма', children: [child]);
  return [
    const StaffHomeScreen(),
    const TicketsScreen(),
    const StaffTicketScreen(1),
    const StaffTicketScreen(2),
    const StaffBookingsScreen(),
    const StaffBookingScreen(FakeStaff.bookingId),
    const DisputesScreen(isWork: false),
    const DisputesScreen(isWork: true),
    const PeopleScreen(),
    const StaffPersonScreen(FakeStaff.clientId),
    const StaffPersonScreen(FakeStaff.masterId),
    const TeamScreen(),
    const StaffLogScreen(),
    form(RefundForm(refundable, refundable.payments.last)),
    form(NoShowForm(booking)),
    form(WorkProblemForm(booking)),
    form(CancelForm(booking)),
    form(BlockForm(client)),
    form(RenameForm(client)),
    form(MasterEditForm(master.id, master.master!)),
    form(WorkEditForm(master.master!.works.first)),
    form(const TeamForm(userId: 13, name: 'Нигора')),
  ];
}

/// Открывает панель по кнопке из профиля и все её экраны.
Future<void> checkStaffScreens(WidgetTester tester) async {
  final server = await FakeServer.install();
  await server.signIn(staff: StaffRole.admin);
  await tester.pumpWidget(const UstaApp());
  await tester.pumpAndSettle();
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  final screens = await staffScreens(server);
  for (final screen in screens) {
    navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
    final problem = tester.takeException();
    expect(
      problem,
      isNull,
      reason: '$screen ${problem is Error ? problem.stackTrace : ''}',
    );
    // На компьютере карточка открывается справа от списка.
    for (final card in [
      find.textContaining('№${FakeStaff.bookingId}'),
      find.text('Мадина'),
    ]) {
      if (!AppLayout.of(tester.element(find.byWidget(screen))).isDesktop) break;
      if (screen is StaffBookingsScreen ||
          screen is DisputesScreen ||
          screen is PeopleScreen ||
          screen is TicketsScreen) {
        if (card.evaluate().isEmpty) continue;
        await tester.tap(card.first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$screen справа');
        break;
      }
    }
    navigator.pop();
    await tester.pumpAndSettle();
  }

  // Роль забрали, пока панель открыта.
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => const StaffHomeScreen()),
  );
  await tester.pumpAndSettle();
  server.me!.remove('staff');
  await session.refresh();
  await tester.pumpAndSettle();
  expect(find.text('Панель для вас закрыта'), findsOneWidget);
  expect(tester.takeException(), isNull);
  await tester.tap(find.text('Выйти из панели'));
  await tester.pumpAndSettle();
  expect(find.byType(StaffHomeScreen), findsNothing);
}
