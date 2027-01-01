import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/staff/staff_support.dart';
import 'package:usta/models/staff/staff_role.dart';
import 'package:usta/screens/account/account_screen.dart';
import 'package:usta/screens/staff/booking_view.dart';
import 'package:usta/screens/staff/person_view.dart';
import 'package:usta/screens/staff/staff_screen.dart';
import 'package:usta/screens/staff/ticket_view.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/staff_entry_card.dart';

import 'fake_server.dart';
import 'fake_staff.dart';

/// Панель админа: деньги, права обеих ролей, повтор запроса и заметки.
void main() {
  late FakeServer server;

  /// Открывает [screen] от имени сотрудника.
  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    StaffRole? role = StaffRole.moderator,
  }) async {
    tester.view
      ..physicalSize = const Size(393, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server = await FakeServer.install();
    await server.signIn(staff: role);
    if (role == StaffRole.admin) server.staff.refundLeft = null;
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder button(String text) => find.widgetWithText(AppButton, text);

  /// Кнопка в вопросе поверх формы.
  Finder sure(String text) =>
      find.descendant(of: find.byType(Dialog), matching: find.text(text));

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) =>
          widget is AppTextField && widget.label == label ||
          widget is AppAmountField && widget.label == label,
    ),
    matching: find.byType(TextField),
  );

  /// В суммах пробелы неразрывные, в проверках пишем обычные.
  Finder textWith(String part) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        (widget.data ?? '')
            .replaceAll(RegExp('[\u00A0\u202F]'), ' ')
            .contains(part),
  );

  int count(String path) =>
      server.requests.where((request) => request == path).length;

  const refund = 'POST /staff/payments/72/refund';

  group('вход в панель', () {
    testWidgets('без роли строки нет', (tester) async {
      await open(tester, const AccountScreen(), role: null);
      expect(find.byType(StaffEntryCard), findsNothing);
    });

    testWidgets('модератор видит пределы, но не сотрудников', (tester) async {
      await open(tester, const AccountScreen());
      await tap(tester, find.byType(StaffEntryCard));
      expect(find.text('Ваши пределы'), findsOneWidget);
      expect(find.text('Сотрудники'), findsNothing);
      expect(find.text('Журнал'), findsOneWidget);
    });

    testWidgets('админ видит сотрудников, пределов у него нет', (tester) async {
      await open(tester, const StaffHomeScreen(), role: StaffRole.admin);
      expect(find.text('Ваши пределы'), findsNothing);
      expect(find.text('Сотрудники'), findsOneWidget);
    });

    testWidgets('роль забрали: панель закрывается сама', (tester) async {
      await open(tester, const StaffHomeScreen());
      server.me!.remove('staff');
      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(find.text('Панель для вас закрыта'), findsOneWidget);
      expect(session.account?.staff, isNull);
    });
  });

  group('возврат', () {
    Future<void> openForm(WidgetTester tester, {StaffRole? role}) async {
      await open(
        tester,
        const StaffBookingScreen(FakeStaff.bookingId),
        role: role ?? StaffRole.moderator,
      );
      await tap(tester, button('Вернуть деньги'));
    }

    Future<void> send(WidgetTester tester) async {
      await tap(tester, button('Вернуть деньги').last);
      await tap(tester, sure('Вернуть деньги'));
    }

    testWidgets('за работу и материалы отдельно, итог до отправки', (
      tester,
    ) async {
      await openForm(tester);
      await tester.enterText(field('За работу, сум'), '300000');
      await tester.enterText(field('За материалы, сум'), '50000');
      await tester.enterText(field('Причина'), 'Плитка отвалилась');
      await tester.pumpAndSettle();
      // Мастеру: 500 000 без десятой части и 100 000 за материалы.
      expect(textWith('550 000'), findsOneWidget);
      await tap(tester, button('Вернуть деньги').last);
      expect(count(refund), 0);
      expect(textWith('Клиент Мадина получит 350 000'), findsOneWidget);
      await tap(tester, sure('Вернуть деньги'));
      expect(server.staff.lastBody, containsPair('labor', 300000));
      expect(server.staff.lastBody, containsPair('materials', 50000));
      expect(server.staff.lastBody, containsPair('left', 950000));
      expect(server.staff.labor, 500000);
      expect(find.text('Плитка отвалилась'), findsNothing);
      expect(find.textContaining('«Плитка отвалилась»'), findsWidgets);
      expect(textWith('Клиенту: Работа 300 000'), findsOneWidget);
    });

    testWidgets('повтор после обрыва деньги второй раз не вернёт', (
      tester,
    ) async {
      await openForm(tester);
      await tester.enterText(field('За работу, сум'), '100000');
      await tester.enterText(field('Причина'), 'Опоздал');
      server.staff.loseAnswer = true;
      await send(tester);
      expect(find.text('Нет связи с сервером'), findsOneWidget);
      final key = server.staff.lastBody!['key'];
      await send(tester);
      expect(count(refund), 2);
      expect(server.staff.lastBody!['key'], key);
      expect(server.staff.labor, 700000);
    });

    testWidgets('сумма изменилась: новая на экране, сама не отправится', (
      tester,
    ) async {
      await openForm(tester);
      await tester.enterText(field('За работу, сум'), '700000');
      await tester.enterText(field('Причина'), 'Не доделал');
      server.staff.labor = 500000;
      await send(tester);
      expect(count(refund), 1);
      expect(textWith('осталось 650 000'), findsOneWidget);
      expect(textWith('Вернуть всё: 650 000'), findsOneWidget);
      // Больше нового остатка не отправить.
      await tap(tester, button('Вернуть деньги').last);
      expect(count(refund), 1);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('модератору мешает предел, админу нет', (tester) async {
      await openForm(tester);
      server.staff.refundLeft = 200000;
      await tap(tester, find.textContaining('Вернуть всё'));
      await tester.enterText(field('Причина'), 'Всё плохо');
      await send(tester);
      expect(textWith('вернуть ещё 200 000'), findsOneWidget);
      expect(server.staff.refunds, isEmpty);

      await tester.pumpWidget(const SizedBox());
      await openForm(tester, role: StaffRole.admin);
      await tap(tester, find.textContaining('Вернуть всё'));
      await tester.enterText(field('Причина'), 'Всё плохо');
      await send(tester);
      expect(server.staff.labor + server.staff.materials, 0);
    });

    testWidgets('без причины и без суммы не отправить', (tester) async {
      await openForm(tester);
      await tap(tester, button('Вернуть деньги').last);
      expect(find.text('Напишите причину'), findsOneWidget);
      expect(find.text('Напишите, сколько вернуть'), findsOneWidget);
      expect(count(refund), 0);
    });
  });

  testWidgets('вернули проезд: в решении проезд, а не работа', (tester) async {
    await open(tester, const SizedBox());
    server.staff.cancelledTravel = 50000;
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const StaffBookingScreen(FakeStaff.bookingId),
          ),
        );
    await tester.pumpAndSettle();
    expect(textWith('Клиенту: Проезд 50 000'), findsOneWidget);
    expect(textWith('Клиенту: Работа'), findsNothing);
  });

  testWidgets('спор о неявке: прав мастер', (tester) async {
    await open(tester, const SizedBox());
    server.staff.openDispute();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const StaffBookingScreen(FakeStaff.bookingId),
          ),
        );
    await tester.pumpAndSettle();
    await tap(tester, button('Решить'));
    await tap(tester, button('Принять решение'));
    expect(find.text('Выберите вариант'), findsOneWidget);
    await tap(tester, find.text('Мастер приходил'));
    await tester.enterText(field('Причина'), 'Есть запись звонка');
    await tap(tester, button('Принять решение'));
    await tap(tester, sure('Принять решение'));
    expect(server.staff.dispute!['winner'], 'master');
    expect(find.text('В пользу мастера'), findsWidgets);
    expect(button('Решить'), findsNothing);
  });

  testWidgets('проблема с работой: вернуть часть', (tester) async {
    await open(tester, const SizedBox());
    server.staff.openProblem();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const StaffBookingScreen(FakeStaff.bookingId),
          ),
        );
    await tester.pumpAndSettle();
    await tap(tester, button('Решить'));
    await tap(tester, find.text('Вернуть часть'));
    await tester.enterText(field('За работу, сум'), '200000');
    await tester.enterText(field('Причина'), 'Половина сделана');
    await tap(tester, button('Принять решение'));
    await tap(tester, sure('Принять решение'));
    expect(server.staff.lastBody, containsPair('laborBack', 200000));
    expect(server.staff.lastBody, containsPair('total', 950000));
    expect(server.staff.problem!['winner'], 'both');
  });

  group('человек', () {
    testWidgets('телефон виден только после причины', (tester) async {
      await open(tester, const StaffPersonScreen(FakeStaff.clientId));
      expect(textWith('90 123'), findsNothing);
      await tap(tester, button('Показать целиком'));
      await tap(tester, button('Показать'));
      expect(count('POST /staff/users/11/contacts'), 0);
      await tester.enterText(field('Причина'), 'Не дозвонились из чата');
      await tap(tester, button('Показать'));
      expect(textWith('90 123'), findsOneWidget);
      expect(server.staff.log.single['action'], 'user.contacts');
    });

    testWidgets('блокировка показывает последствия и переспрашивает', (
      tester,
    ) async {
      await open(tester, const StaffPersonScreen(FakeStaff.clientId));
      await tap(tester, button('Заблокировать'));
      // Без срока и на месяц может только админ.
      expect(find.text('Без срока'), findsNothing);
      expect(find.text('30 дней'), findsNothing);
      await tap(tester, find.text('7 дней'));
      expect(
        find.text('Отменятся, проезд вернётся клиенту: 2'),
        findsOneWidget,
      );
      await tester.enterText(field('Причина для человека'), 'Грубит мастерам');
      await tap(tester, button('Заблокировать').last);
      expect(server.staff.block, isNull);
      expect(find.textContaining('Отменятся 2 заказа.'), findsOneWidget);
      await tap(tester, sure('Заблокировать'));
      expect(server.staff.lastBody!['days'], 7);
      expect(find.text('Снять блокировку'), findsOneWidget);
      expect(find.textContaining('№501, №502'), findsOneWidget);
    });
  });

  group('поддержка', () {
    Finder input() => find.descendant(
      of: find.byType(AppBottomBar),
      matching: find.byType(TextField),
    );

    testWidgets('взять, ответить, заметка не уходит человеку', (tester) async {
      await open(tester, const StaffTicketScreen(1));
      expect(input(), findsNothing);
      await tap(tester, button('Взять в работу'));
      await tester.enterText(input(), 'Разбираемся');
      await tester.pumpAndSettle();
      // Черновик ответа в заметку не попадает.
      await tap(tester, find.text('Заметка для своих'));
      expect(find.text('Это заметка: человек её не увидит'), findsOneWidget);
      expect(tester.widget<TextField>(input()).controller!.text, isEmpty);
      await tester.enterText(input(), 'Похоже, врёт');
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Отправить'));
      await tap(tester, find.text('Ответ человеку'));
      expect(tester.widget<TextField>(input()).controller!.text, 'Разбираемся');
      await tap(tester, find.byTooltip('Отправить'));
      expect(count('POST /staff/support/tickets/1/notes'), 1);
      expect(count('POST /staff/support/tickets/1/messages'), 1);
      final sent = server.staff.messages[1]!;
      expect(sent[1]['internal'], true);
      expect(sent[1]['text'], 'Похоже, врёт');
      expect(sent[2]['internal'], false);
      expect(find.textContaining('Заметка, человек не видит'), findsOneWidget);
    });

    testWidgets('уже взял другой: видно, кто', (tester) async {
      await open(tester, const StaffTicketScreen(1));
      server.staff.tickets.first['assignee'] = {'id': 13, 'name': 'Нигора'};
      await tap(tester, button('Взять в работу'));
      expect(find.textContaining('Нигора'), findsWidgets);
      expect(input(), findsNothing);
    });

    testWidgets('написал ещё: закрыть не даст', (tester) async {
      await open(tester, const StaffTicketScreen(1));
      await tap(tester, button('Взять в работу'));
      final ticket = await staffSupport.open(1);
      server.staff.addMessage(1, 'И ещё вопрос', from: 'user');
      await expectLater(staffSupport.close(ticket), throwsA(anything));
      expect(server.staff.tickets.first['state'], isNot('closed'));
    });
  });
}
