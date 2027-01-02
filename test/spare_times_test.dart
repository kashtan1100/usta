import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/schedule.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/schedule.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/home/home_menu.dart';
import 'package:usta/screens/move/moves_screen.dart';
import 'package:usta/screens/move/spare_times_screen.dart';
import 'package:usta/screens/order/order_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

/// Запасные времена: клиент отмечает, когда ещё может, мастер берёт любое.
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
    tester.view.physicalSize = const Size(390, 2200);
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
  String day(int days) => dayText(FakeServer.day(days));

  Future<void> pickDay(WidgetTester tester, int days) async {
    final key = find.byKey(ValueKey(FakeServer.day(days)));
    if (key.evaluate().isEmpty) {
      await tap(tester, find.byTooltip('Следующий месяц'));
    }
    await tap(tester, key);
  }

  VoidCallback? chip(WidgetTester tester, String label) =>
      tester.widget<AppChip>(find.widgetWithText(AppChip, label)).onTap;

  group('клиент', () {
    setUp(() => server.signIn());

    Future<void> fillOrder(WidgetTester tester) async {
      await start(tester);
      await tap(tester, find.text('Жасур'));
      await tap(tester, find.text('Позвать мастера'));
      expect(find.byType(OrderScreen), findsOneWidget);
      // Пока нет главного времени, о запасных не спрашиваем.
      expect(button('Могу и в другое время'), findsNothing);
      await pickDay(tester, 1);
      await tap(tester, find.text('9–12'));
    }

    testWidgets('отмечает запасные в заявке, занятое не отметить', (
      tester,
    ) async {
      server.taken.add('${day(1)} 15');
      await fillOrder(tester);
      await tap(tester, button('Могу и в другое время'));
      expect(find.byType(SpareTimesScreen), findsOneWidget);
      await tap(tester, find.text('Отдельные окна'));
      // Открыт день главного времени, само оно запасным быть не может.
      expect(chip(tester, '9–12'), isNull);
      expect(chip(tester, '15–18 · Занято'), isNull);
      await tap(tester, find.text('15–18 · Занято'));
      expect(find.text('Вам удобно и в другое время'), findsNothing);

      await tap(tester, find.text('12–15'));
      await pickDay(tester, 3);
      await tap(tester, find.text('18–21'));
      await tap(tester, find.text('9–12'));
      final calendar = tester.widget<AppCalendar>(find.byType(AppCalendar));
      expect(calendar.isMarked!(FakeServer.day(1)), isTrue);
      expect(calendar.isMarked!(FakeServer.day(2)), isFalse);
      expect(find.byTooltip(RegExp('Убрать: .*, 9–12, 18–21')), findsOneWidget);
      await tap(tester, find.widgetWithText(AppChip, '18–21'));
      await tap(tester, button('Готово'));

      expect(find.byType(OrderScreen), findsOneWidget);
      expect(find.byTooltip(RegExp('Убрать: ')), findsNWidgets(2));
      expect(button('Изменить список'), findsOneWidget);
      // Главным сделали запасное: во втором списке ему не место.
      await tap(tester, find.text('12–15'));
      expect(find.byTooltip(RegExp('Убрать: ')), findsOneWidget);
      await tap(tester, find.widgetWithText(AppChip, '9–12'));
      expect(find.byTooltip(RegExp('Убрать: ')), findsNWidgets(2));
    });

    testWidgets('не больше, чем разрешил сервер; старый сервер их не знает', (
      tester,
    ) async {
      server.spareMax = 2;
      await fillOrder(tester);
      await tap(tester, button('Могу и в другое время'));
      await tap(tester, find.text('Отдельные окна'));
      await tap(tester, find.text('12–15'));
      await tap(tester, find.text('15–18'));
      expect(text('Отмечено 2 времени, больше нельзя'), findsOneWidget);
      expect(chip(tester, '18–21'), isNull);
      // Снять можно, и тогда снова можно отметить.
      await tap(tester, find.widgetWithText(AppChip, '12–15'));
      expect(chip(tester, '18–21'), isNotNull);

      server.spareMax = 0;
      await tap(tester, button('Готово'));
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(button('Изменить список'), findsNothing);
    });

    testWidgets('много дней за один раз, два отрезка', (tester) async {
      // Все дни в одном месяце, сколько бы ни было сегодня.
      var first = 2;
      while (FakeServer.day(first).month != FakeServer.day(first + 6).month) {
        first++;
      }
      server.taken.add('${day(first + 1)} 12');
      await fillOrder(tester);
      await tap(tester, button('Могу и в другое время'));
      await pickDay(tester, first);
      await pickDay(tester, first + 2);
      expect(text('Занятое время пропустили'), findsOneWidget);
      await tap(tester, find.widgetWithText(AppChip, '9–12'));
      // Второй отрезок добавляется к первому, часы те же.
      await pickDay(tester, first + 4);
      await pickDay(tester, first + 6);
      // Дни подряд с одинаковыми часами стоят одной строкой.
      expect(find.byTooltip(RegExp('Убрать: .*, 12–21')), findsNWidgets(3));
      expect(find.byTooltip(RegExp('Убрать: .*, 15–21')), findsOneWidget);
      await tap(tester, find.byTooltip(RegExp('Убрать: .*, 15–21')));
      await tap(tester, button('Готово'));
      expect(find.byTooltip(RegExp('Убрать: ')), findsNWidgets(3));
    });

    testWidgets('отрезок длиннее предела: остаются ближайшие', (tester) async {
      server.spareMax = 5;
      var first = 2;
      while (FakeServer.day(first).month != FakeServer.day(first + 2).month) {
        first++;
      }
      await fillOrder(tester);
      await tap(tester, button('Могу и в другое время'));
      await pickDay(tester, first);
      await pickDay(tester, first + 2);
      expect(text('Отмечено 5 времён, больше нельзя'), findsOneWidget);
      expect(find.byTooltip(RegExp('Убрать: .*, 9–21')), findsOneWidget);
      expect(find.byTooltip(RegExp('Убрать: .*, 9–12')), findsOneWidget);
    });

    test('список уходит вместе с заявкой', () async {
      await catalog.load();
      final booking = await bookings.create(
        master: catalog.byId(3)!,
        day: FakeServer.day(1),
        hour: 9,
        task: 'Кран',
        address: 'Чиланзар',
        spares: [(FakeServer.day(2), 9), (FakeServer.day(3), 12)],
      );
      expect(booking.can(BookingAction.spare), isTrue);
      expect(booking.freeSpares.map((spare) => spare.window), [
        (FakeServer.day(2), 9),
        (FakeServer.day(3), 12),
      ]);
      expect(booking.bestSpare!.window, (FakeServer.day(2), 9));
    });

    testWidgets('правит список, пока мастер не ответил', (tester) async {
      server.addBooking(
        body: {
          'spares': server.sparesJson([(2, 9)]),
        },
      );
      await start(tester);
      await openTab(tester);
      await tap(tester, text('Мастер ответит до'));
      expect(find.text('Вам удобно и в другое время'), findsOneWidget);
      await tap(tester, button('Изменить список'));
      await tap(tester, find.byTooltip(RegExp('Убрать: ')));
      await tap(tester, find.text('Отдельные окна'));
      await pickDay(tester, 4);
      await tap(tester, find.text('15–18'));
      await tap(tester, button('Сохранить'));
      expect(server.bodies.last, {
        'times': [
          {'day': day(4), 'hour': 15},
        ],
      });
      expect(find.byType(BookingScreen), findsOneWidget);
      expect(text('Мастер видит новый список'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('мастер взял запасное: ясно, когда он приедет', (tester) async {
      server.addBooking(
        days: 3,
        hour: 12,
        status: 'accepted',
        body: {'wantedAt': windowStart(FakeServer.day(1), 9).toIso8601String()},
      );
      await start(tester);
      await openTab(tester);
      final note = find.textContaining(
        RegExp('Мастер приедет .*12–15. Вы просили завтра, 9–12'),
      );
      expect(note, findsOneWidget);
      await tap(tester, note);
      expect(note, findsOneWidget);
      // Обычная запись: новым временем не называем.
      expect(find.text('Новое время'), findsNothing);
    });

    testWidgets('мастер перенёс: видно сразу, отказ без последствий', (
      tester,
    ) async {
      final booking = server.addBooking(
        days: 2,
        hour: 15,
        status: 'accepted',
        body: {
          'movedFrom': windowStart(FakeServer.day(1), 9).toIso8601String(),
          'travel': FakeServer.travelJson(
            offers: [50000],
            agreed: true,
            payment: 'paid',
            refundUntil: windowStart(FakeServer.day(2), 15),
          ),
        },
      );
      await start(tester);
      await openTab(tester);
      expect(find.text('Новое время'), findsOneWidget);
      expect(text('Было: завтра, 9–12. Теперь: '), findsOneWidget);
      await tap(tester, text('Мастер перенёс запись'));
      expect(text('на вас это не повлияет'), findsOneWidget);
      await tap(tester, button('Отменить запись'));
      expect(text('за проезд вернутся вам'), findsOneWidget);
      await tap(tester, button('Отменить запись').last);
      expect(booking['status'], 'cancelled');
      expect(text('деньги возвращаются'), findsOneWidget);
      await wait(tester);
    });
  });

  group('мастер', () {
    setUp(() => server.signIn(form: form));

    testWidgets('принимает сразу на запасное время', (tester) async {
      server.taken.add('${day(2)} 12');
      final booking = server.addBooking(
        toMe: true,
        body: {
          'spares': server.sparesJson([(2, 9), (2, 12), (3, 15)]),
        },
      );
      await start(tester);
      await openTab(tester);
      expect(text('Клиенту удобны ещё 2 времени'), findsOneWidget);
      await tap(tester, button('Принять'));
      expect(text('клиент выбрал первым'), findsOneWidget);
      await tap(tester, text('15–18'));
      // Часы приезда теперь этого окна.
      await tap(tester, find.text('16:30'));
      await tap(tester, button('Принять').last);
      expect(server.bodies.last, {
        'day': day(3),
        'hours': [15],
        'arriveAt': '16:30',
      });
      expect(booking['status'], 'accepted');
      expect(
        booking['startsAt'],
        windowStart(FakeServer.day(3), 15).toIso8601String(),
      );
      await wait(tester);
    });

    testWidgets('запасное успели занять: заявка осталась', (tester) async {
      final booking = server.addBooking(
        toMe: true,
        body: {
          'spares': server.sparesJson([(3, 15)]),
        },
      );
      await start(tester);
      await openTab(tester);
      await tap(tester, button('Принять'));
      await tap(tester, text('15–18'));
      server.taken.add('${day(3)} 15');
      await tap(tester, button('Принять').last);
      expect(booking['status'], 'pending');
      expect(text('Это время уже заняли'), findsOneWidget);
      await wait(tester);
      expect(text('Клиенту удобно'), findsNothing);
    });

    testWidgets('главное занято: перенос одним нажатием', (tester) async {
      final booking = server.addMoving(
        toMe: true,
        turn: 'master',
        body: {
          'actions': ['decline', 'propose', 'shift'],
          'spares': server.sparesJson([(1, 15), (4, 9)]),
        },
      );
      await start(tester);
      await openTab(tester);
      await tap(tester, text('1 клиент ждёт'));
      await tap(tester, button('Перенести на завтра, 15–18'));
      expect(server.bodies.last, {
        'day': day(1),
        'hours': [15],
      });
      expect(booking['status'], 'accepted');
      expect(text('клиент записан на новое время'), findsOneWidget);
      await wait(tester);
    });

    testWidgets(
      'в переносе выбирает другое из отмеченных или предлагает своё',
      (tester) async {
        server.addMoving(
          toMe: true,
          turn: 'master',
          body: {
            'actions': ['decline', 'propose', 'shift'],
            'spares': server.sparesJson([(1, 15), (4, 9)]),
          },
        );
        await start(tester);
        await openTab(tester);
        await tap(tester, text('1 клиент ждёт'));
        expect(find.byType(MovesScreen), findsOneWidget);
        // Предлагать своё уже не главное.
        expect(button('Предложить'), findsNothing);
        await tap(tester, button('Предложить другое время'));
        expect(button('Предложить'), findsOneWidget);
        await tap(tester, text(', 9–12').last);
        await tap(tester, button('Уточнить часы'));
        await tap(tester, find.text('9–15'));
        await tap(tester, find.text('10:00'));
        await tap(tester, button('Перенести запись'));
        expect(server.bodies.last, {
          'day': day(4),
          'hours': [9, 12],
          'arriveAt': '10:00',
        });
        await wait(tester);
      },
    );

    testWidgets('клиент добавил время, пока выбирает: кнопка в списке', (
      tester,
    ) async {
      final booking = server.addMoving(
        toMe: true,
        options: [(2, 9, true)],
        body: {
          'actions': ['decline', 'shift'],
          'spares': server.sparesJson([(4, 9)]),
        },
      );
      await start(tester);
      await openTab(tester);
      await tap(tester, text('Перенести на '));
      expect(booking['status'], 'accepted');
      await wait(tester);
    });

    testWidgets('клиент назвал цену проезда: перенос её принимает', (
      tester,
    ) async {
      server.addMoving(
        toMe: true,
        turn: 'master',
        body: {
          'actions': ['decline', 'propose', 'shift'],
          'spares': server.sparesJson([(1, 15)]),
          'travel': FakeServer.travelJson(offers: [70000, 50000]),
        },
      );
      await start(tester);
      await openTab(tester);
      await tap(tester, text('1 клиент ждёт'));
      expect(text('сразу спишутся у клиента'), findsOneWidget);
      await tap(tester, button('Перенести на завтра, 15–18'));
      expect(server.bodies.last['price'], 50000);
      await wait(tester);
    });

    testWidgets('переносит принятую: предупреждаем, что это один раз', (
      tester,
    ) async {
      final booking = server.addBooking(
        toMe: true,
        days: 3,
        status: 'accepted',
        actions: ['shift'],
        body: {
          'spares': server.sparesJson([(4, 12)]),
          'shiftUntil': windowStart(FakeServer.day(2), 21).toIso8601String(),
        },
      );
      await start(tester);
      await openTab(tester);
      await pickDay(tester, 3);
      await tap(tester, find.text('Нигора').first);
      await tap(tester, button('Перенести запись'));
      expect(text('засчитается как ваш отказ'), findsOneWidget);
      await tap(tester, button('Перенести запись').last);
      expect(server.bodies.last, {
        'day': day(4),
        'hours': [12],
      });
      expect(booking['movedFrom'], isNotNull);
      expect(text('Вы перенесли запись. Было: '), findsOneWidget);
      expect(button('Перенести запись'), findsNothing);
      await wait(tester);
    });
  });
}
