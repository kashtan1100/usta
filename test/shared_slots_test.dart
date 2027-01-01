import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/json.dart';
import 'package:usta/data/schedule.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/schedule.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/home/home_menu.dart';
import 'package:usta/screens/move/moves_screen.dart';
import 'package:usta/screens/move/pick_time_screen.dart';
import 'package:usta/screens/search/search_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

/// Одно время просят несколько клиентов: занятые окна, перенос и ответы.
void main() {
  const form = MasterForm(
    trades: {Trade.plumber},
    experience: Experience.from1to3,
    fullName: 'Шерзод Каримов',
    districts: 'Чиланзар',
    priceFrom: 150000,
  );

  late FakeServer server;

  setUp(() async => server = await FakeServer.install());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester) => tap(
    tester,
    find.descendant(of: find.byType(HomeMenu), matching: find.text('Записи')),
  );

  /// Сообщение внизу закрылось, список обновился.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  Finder text(String part) => find.textContaining(part);
  Finder button(String label) => find.widgetWithText(AppButton, label);
  String window(int days, int hour) => '${dayText(FakeServer.day(days))} $hour';
  AppCalendar calendar(WidgetTester tester) =>
      tester.widget<AppCalendar>(find.byType(AppCalendar));

  Future<void> openOrder(WidgetTester tester) async {
    await start(tester);
    await tap(tester, find.text('Жасур'));
    await tap(tester, find.text('Позвать мастера'));
  }

  Future<void> pickDay(WidgetTester tester, int days) async {
    final day = find.byKey(ValueKey(FakeServer.day(days)));
    if (day.evaluate().isEmpty) {
      await tap(tester, find.byTooltip('Следующий месяц'));
    }
    await tap(tester, day);
  }

  group('занятое время', () {
    testWidgets('занятый день красный и не выбирается, занятое окно тоже', (
      tester,
    ) async {
      for (final hour in windowHours) {
        server.taken.add(window(2, hour));
      }
      server.taken.add(window(3, 12));
      server.wanted[window(3, 15)] = 2;
      await openOrder(tester);
      final (full, part) = (FakeServer.day(2), FakeServer.day(3));
      expect(calendar(tester).isBusy!(full), isTrue);
      expect(calendar(tester).isEnabled(full), isFalse);
      expect(calendar(tester).isBusy!(part), isFalse);
      // Сегодня записаться уже нельзя, но это не «занято».
      expect(calendar(tester).isBusy!(FakeServer.day(0)), isFalse);
      expect(calendar(tester).isEnabled(FakeServer.day(0)), isFalse);
      // Не только цветом: пояснение и слово для тех, кто слушает экран.
      expect(find.text('Красный: всё время занято'), findsOneWidget);

      await pickDay(tester, 2);
      expect(calendar(tester).isSelected(full), isFalse);
      expect(
        find.descendant(
          of: find.byType(AppCalendar),
          matching: find.bySemanticsLabel(RegExp(', Занято')),
        ),
        findsWidgets,
      );

      await pickDay(tester, 3);
      await tap(tester, find.text('12–15 · Занято'));
      expect(text('Мастер ответит до'), findsNothing);
      await tap(tester, find.text('15–18'));
      expect(text('Это время уже просят 2 человека'), findsOneWidget);
      expect(text('получит тот, кто попросил раньше'), findsOneWidget);
      await tap(tester, find.text('9–12'));
      expect(text('уже просят'), findsNothing);
      expect(text('запись подтвердится сама'), findsOneWidget);
    });

    testWidgets('заняты все дни: сказано прямо и есть другие мастера', (
      tester,
    ) async {
      for (var days = 1; days <= 60; days++) {
        for (final hour in windowHours) {
          server.taken.add(window(days, hour));
        }
      }
      await openOrder(tester);
      expect(find.text('Все дни заняты'), findsOneWidget);
      expect(calendar(tester).isBusy!(FakeServer.day(5)), isTrue);
      expect(
        tester.widget<AppButton>(button('Отправить заявку')).onPressed,
        isNull,
      );
      await tap(tester, button('Другие мастера'));
      expect(find.byType(SearchScreen), findsOneWidget);
    });

    test('выходной, занятый день и день с просьбами различаются', () {
      final slots = freeSlotsFromJson({
        'from': '2027-01-04',
        'to': '2027-03-05',
        'answerBy': '2027-01-04T05:00:00Z',
        'pausedUntil': null,
        'days': [
          {
            'day': '2027-01-05',
            'hours': [12, 15],
          },
        ],
        'busy': [
          {
            'day': '2027-01-05',
            'hours': [9],
          },
          {
            'day': '2027-01-06',
            'hours': [9, 12],
          },
        ],
        'wanted': [
          {'day': '2027-01-05', 'hour': 12, 'count': 2},
        ],
      });
      final day = DateTime.utc(2027, 1, 5);
      expect(slots.isFull(day), isFalse);
      expect(slots.isFull(DateTime.utc(2027, 1, 6)), isTrue);
      expect(slots.isFull(DateTime.utc(2027, 1, 7)), isFalse);
      expect(slots.isBusy(day, 9), isTrue);
      expect(slots.isBusy(day, 18), isFalse);
      expect(slots.freeFrom(day, 12), [12, 15]);
      expect(slots.freeFrom(day, 9), isEmpty);
      expect(slots.wanted[(day, 12)], 2);
    });
  });

  group('клиент', () {
    setUp(() => server.signIn());

    Future<void> openMove(WidgetTester tester) async {
      await start(tester);
      await openTab(tester);
      await tap(tester, button('Выбрать время'));
      expect(find.byType(BookingScreen), findsOneWidget);
    }

    testWidgets('соглашается на предложенное время', (tester) async {
      final booking = server.addMoving(
        options: [(1, 15, true), (2, 9, true), (3, 9, false)],
      );
      await openMove(tester);
      expect(text('мастер уже занят'), findsOneWidget);
      expect(find.text('Мастер предлагает'), findsOneWidget);
      expect(text('Примерно в 16:00'), findsOneWidget);
      // Пока не выбрал, соглашаться не на что. Занятое не выбрать.
      final take = button('Согласиться на это время');
      expect(tester.widget<AppButton>(take).onPressed, isNull);
      expect(find.text('Занято'), findsOneWidget);
      await tap(tester, find.text('Занято'));
      expect(tester.widget<AppButton>(take).onPressed, isNull);

      await tap(tester, text('15–18'));
      await tap(tester, take);
      expect(server.bodies.last, {'optionId': 1});
      expect(booking['status'], 'accepted');
      expect(find.text('Договорились, запись подтверждена'), findsOneWidget);
      expect(find.text('Мастер приедет примерно в 16:00'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('вариант успели занять: сказано, что осталось', (tester) async {
      server.addMoving(options: [(1, 15, true), (2, 9, true)]);
      await openMove(tester);
      await tap(tester, text('15–18'));
      server.taken.add(window(1, 15));
      await tap(tester, button('Согласиться на это время'));
      expect(text('Остался 1 вариант'), findsOneWidget);
      expect(find.text('Занято'), findsOneWidget);
      await wait(tester);

      // Последний уже выбран. Заняли и его: остаётся своё время.
      server.taken.add(window(2, 9));
      await tap(tester, button('Согласиться на это время'));
      expect(text('других вариантов не осталось'), findsOneWidget);
      expect(button('Согласиться на это время'), findsNothing);
      await wait(tester);
    });

    testWidgets('выбирает своё время, не дожидаясь мастера', (tester) async {
      final booking = server.addMoving(turn: 'master');
      server.taken.add(window(1, 9));
      await start(tester);
      await openTab(tester);
      // Отвечать он не обязан: ждём мастера.
      expect(find.text('Ждут ответа'), findsOneWidget);
      await tap(tester, text('Предложит другое до'));
      expect(text('Можно не ждать'), findsOneWidget);
      await tap(tester, button('Выбрать время'));
      expect(find.byType(PickTimeScreen), findsOneWidget);
      await tap(tester, button('Отправить мастеру'));
      expect(find.text('Выберите, когда нужен мастер'), findsOneWidget);
      await pickDay(tester, 1);
      expect(find.text('9–12 · Занято'), findsOneWidget);
      await tap(tester, find.text('18–21'));
      await tap(tester, button('Отправить мастеру'));
      expect(server.bodies.last, {
        'day': dayText(FakeServer.day(1)),
        'hour': 18,
      });
      expect(booking['status'], 'pending');
      expect(find.byType(BookingScreen), findsOneWidget);
      expect(find.text('Новое время отправлено мастеру'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('цена проезда согласована: сначала спросим про списание', (
      tester,
    ) async {
      server.addMoving(
        options: [(1, 15, true)],
        body: {
          'travel': FakeServer.travelJson(offers: [50000], agreed: true),
        },
      );
      await openMove(tester);
      // Вариант один, он и выбран. Пробелы в сумме неразрывные.
      final pay = find.ancestor(
        of: find.textContaining(RegExp(r'Оплатить 50\s000\sсум')),
        matching: find.byType(AppButton),
      );
      await tap(tester, pay);
      expect(text('Деньги спишутся сразу'), findsOneWidget);
      await tap(tester, button('Назад'));
      expect(server.bodies, isEmpty);
      await tap(tester, pay);
      await tap(tester, pay.last);
      expect(server.bodies.last, {
        'optionId': 1,
        'price': 50000,
        'agreeToPay': true,
      });
      await wait(tester);
    });

    testWidgets('мастер промолчал: своё время или другой мастер', (
      tester,
    ) async {
      server.addMoving(silent: true);
      await openMove(tester);
      expect(text('вовремя ничего не предложил'), findsOneWidget);
      await tap(tester, button('Другие мастера'));
      expect(find.byType(SearchScreen), findsOneWidget);
    });
  });

  group('мастер', () {
    setUp(() => server.signIn(form: form));

    testWidgets('принял одного: остальные в одном месте, время подставлено', (
      tester,
    ) async {
      server.addBooking(toMe: true, body: {'rivals': 2});
      await start(tester);
      await openTab(tester);
      expect(text('просят ещё 2 клиента'), findsOneWidget);
      await tap(tester, find.text('Принять'));
      expect(text('им вы потом предложите другое'), findsOneWidget);
      // Остальные переходят в перенос на сервере.
      server
        ..addMoving(toMe: true, turn: 'master')
        ..addMoving(
          toMe: true,
          turn: 'master',
          suggested: [(2, 9), (2, 12)],
          body: {'clientName': 'Тимур'},
        );
      await tap(tester, find.text('Принять').last);
      expect(text('Остальным предложите другое время'), findsOneWidget);
      await wait(tester);
      expect(text('2 клиента ждут'), findsOneWidget);

      await tap(tester, text('2 клиента ждут'));
      expect(find.byType(MovesScreen), findsOneWidget);
      expect(find.text('Тимур'), findsOneWidget);
      await tap(tester, button('Предложить').first);
      final tomorrow = dayText(FakeServer.day(1));
      expect(server.bodies.last, {
        'options': [
          for (final hour in [12, 15, 18])
            {
              'day': tomorrow,
              'hours': [hour],
            },
        ],
      });
      expect(find.text('Клиенты выбирают'), findsOneWidget);
      await wait(tester);

      // Второму: одно время убрать, одно добавить, с часом приезда.
      await tap(tester, find.byTooltip(RegExp('Убрать: .*9–12')));
      await tap(tester, button('Добавить время'));
      expect(find.byType(PickTimeScreen), findsOneWidget);
      await pickDay(tester, 3);
      await tap(tester, find.text('15–18'));
      await tap(tester, find.text('15–21'));
      await tap(tester, find.text('16:30'));
      await tap(tester, button('Готово'));
      expect(text('15–21, примерно в 16:30'), findsOneWidget);
      await tap(tester, button('Предложить'));
      expect(server.bodies.last, {
        'options': [
          {
            'day': dayText(FakeServer.day(2)),
            'hours': [12],
          },
          {
            'day': dayText(FakeServer.day(3)),
            'hours': [15, 18],
            'arriveAt': '16:30',
          },
        ],
      });
      await wait(tester);
    });

    testWidgets('закрыл время с заявками: предупредили и сказали, кому', (
      tester,
    ) async {
      server
        ..addBooking(toMe: true, days: 2)
        ..fullDays = [dayText(FakeServer.day(4))]
        ..moved = 1;
      await start(tester);
      await openTab(tester);
      expect(calendar(tester).isBusy!(FakeServer.day(4)), isTrue);
      expect(calendar(tester).isEnabled(FakeServer.day(4)), isTrue);
      await tap(tester, find.text('Профиль'));
      await tap(tester, find.text('Моё расписание'));
      expect(calendar(tester).isBusy!(FakeServer.day(4)), isTrue);
      await pickDay(tester, 2);
      await tap(tester, button('Сохранить'));
      expect(text('ждёт ответа 1 заявка'), findsOneWidget);
      await tap(tester, button('Сохранить').last);
      expect(text('Предложите другое время: 1 клиенту'), findsOneWidget);
      await wait(tester);
    });
  });

  test('сервер новее или старее приложения: список не падает', () async {
    await server.signIn(form: form);
    server
      ..addMoving(
        toMe: true,
        turn: 'master',
        body: {
          'silence': {
            'result': 'something',
            'cost': 1,
            'level': 'ok',
            'pauseDays': null,
          },
        },
      )
      ..addMoving(reason: 'new_reason', options: [(1, 12, true)])
      ..addBooking(status: 'frozen')
      ..addBooking(
        status: 'expired',
        body: {
          'move': {'reason': 'taken', 'silent': true},
        },
      );
    final old = server.addBooking();
    for (final key in ['move', 'rivals', 'arriveAt', 'windowEndsAt']) {
      old.remove(key);
    }
    await bookings.load();
    expect(bookings.error, isNull);
    final list = bookings.list!;
    expect(list, hasLength(4));
    expect(list[0].silence!.result, isNull);
    expect(list[0].needsAnswer, isTrue);
    expect(list[1].move!.reason, MoveReason.taken);
    expect(list[1].isVisit, isFalse);
    expect(list[2].move!.silent, isTrue);
    expect(list[3].move, isNull);

    // Прежний сервер занятых окон не присылал.
    final slots = freeSlotsFromJson({
      'from': '2027-01-04',
      'to': '2027-03-05',
      'answerBy': '2027-01-04T05:00:00Z',
      'days': <Object>[],
    });
    expect(slots.isAllBusy, isFalse);
  });
}
