import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/nearby.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/order/order_screen.dart';
import 'package:usta/screens/profile/profile_screen.dart';
import 'package:usta/screens/reliability/reliability_screen.dart';
import 'package:usta/screens/schedule/schedule_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/accepts_note.dart';
import 'package:usta/widgets/master_row.dart';

import 'fake_server.dart';
import 'reliability_states.dart';

/// Надёжность на экранах: последствия отказа, уровень мастера и что видит
/// клиент.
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

  NavigatorState navigator(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> start(WidgetTester tester, {bool isMaster = true}) async {
    if (isMaster) await server.signIn(form: form);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  Future<void> push(WidgetTester tester, Widget screen) async {
    navigator(tester).push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(AppButton, label);

  Future<Map<String, dynamic>> open(
    WidgetTester tester,
    Map<String, dynamic> body, {
    List<String>? actions,
  }) async {
    await start(tester);
    final json = server.addBooking(toMe: true, actions: actions, body: body);
    await bookings.load();
    await push(tester, BookingScreen(bookings.byId(json['id'] as int)!));
    return json;
  }

  group('отказ', () {
    testWidgets('видно, чем кончится, до нажатия', (tester) async {
      final json = await open(tester, answerJson('paused'));
      // Не кнопка: главное здесь принять.
      expect(button('Отказать'), findsNothing);
      expect(find.widgetWithText(AppLinkButton, 'Отказать'), findsOneWidget);
      await tap(tester, find.text('Отказать'));
      expect(
        find.text('После отказа новых заявок не будет 7 дней'),
        findsOneWidget,
      );
      await tap(tester, button('Назад'));
      expect(json['status'], 'pending');

      await tap(tester, find.text('Отказать'));
      await tap(tester, button('Отказать'));
      expect(json['status'], 'declined');
      // Уровень мог смениться.
      expect(server.requests, contains('GET /me/reliability'));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('последствия обновляются, пока мастер читает', (tester) async {
      final json = await open(tester, answerJson('ok'));
      await tap(tester, find.text('Отказать'));
      expect(find.textContaining('пока ничего не изменит'), findsOneWidget);
      json.addAll(answerJson('lowered'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.text('После отказа вас будут показывать ниже в каталоге'),
        findsOneWidget,
      );
      // Клиент отменил сам: отказывать уже некому.
      json.addAll({'status': 'cancelled', 'actions': <String>[]});
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(button('Отказать'), findsNothing);
      await tap(tester, button('Назад'));
    });

    testWidgets('вместо отказа: закрыть день', (tester) async {
      final json = await open(tester, answerJson('warning'));
      await tap(tester, find.text('Отказать'));
      await tap(tester, find.text('Закрыть этот день'));
      expect(find.byType(ScheduleScreen), findsOneWidget);
      expect(json['status'], 'pending');
    });

    testWidgets('вместо отказа: цена за проезд и время клиента', (
      tester,
    ) async {
      final json = await open(
        tester,
        {
          ...answerJson('ok', cost: 0.5, silence: 'expired'),
          'travel': FakeServer.travelJson(offers: []),
          'spares': server.sparesJson([(2, 9)]),
        },
        actions: ['accept', 'offer', 'decline'],
      );
      await tap(tester, find.text('Отказать'));
      expect(find.textContaining('весит меньше'), findsOneWidget);
      await tap(tester, find.text('Взять другое время'));
      expect(find.text('Принять заявку'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Отказать'));
      await tap(tester, find.text('Назвать цену'));
      expect(button('Предложить цену'), findsOneWidget);
      expect(json['status'], 'pending');
    });

    testWidgets('время отдали другому: в счёт не идёт', (tester) async {
      await start(tester);
      final json = server.addMoving(
        toMe: true,
        turn: 'master',
        body: answerJson('ok', cost: 0, silence: 'clientChooses'),
      );
      await bookings.load();
      await push(tester, BookingScreen(bookings.byId(json['id'] as int)!));
      await tap(tester, find.text('Отказать'));
      expect(find.textContaining('в счёт не пойдёт'), findsOneWidget);
      expect(find.textContaining('это не отказ'), findsOneWidget);
    });
  });

  testWidgets('молчание: мастеру правда, клиенту спокойно', (tester) async {
    await open(
      tester,
      {
        ...answerJson('lowered', silence: 'expired'),
        'travel': FakeServer.travelJson(offers: []),
      },
      actions: ['accept', 'offer', 'decline'],
    );
    expect(find.textContaining('пойдёт в счёт как отказ'), findsOneWidget);
    expect(
      find.text('Если не ответить, вас будут показывать ниже в каталоге'),
      findsOneWidget,
    );
    navigator(tester).pop();
    await tester.pumpAndSettle();

    final mine = server.addBooking(
      body: {'travel': FakeServer.travelJson(offers: [])},
    );
    await bookings.load();
    await push(tester, BookingScreen(bookings.byId(mine['id'] as int)!));
    expect(find.textContaining('на рейтинг это не повлияет'), findsOneWidget);
    navigator(tester).pop();
    await tester.pumpAndSettle();

    for (final (offers, text) in [
      (<int>[], 'Такое идёт в счёт как отказ'),
      ([50000], 'На вас это не повлияло'),
      ([50000, 30000], 'Такое идёт в счёт как отказ'),
    ]) {
      final json = server.addBooking(
        toMe: true,
        status: 'expired',
        days: -1,
        body: {'travel': FakeServer.travelJson(offers: offers)},
      );
      await bookings.load();
      await push(tester, BookingScreen(bookings.byId(json['id'] as int)!));
      expect(find.textContaining(text), findsOneWidget, reason: '$offers');
      navigator(tester).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('кабинет: уровень, объяснение и записи', (tester) async {
    server.reliability = reliabilityJson(server, 'warning');
    await start(tester);
    server.addBooking(toMe: true, status: 'declined');
    await push(tester, const ProfileScreen());
    expect(find.text('Предупреждение'), findsOneWidget);
    const next = 'Ещё 1 отказ, и вас будут показывать ниже в каталоге';
    expect(find.text(next), findsOneWidget);

    await tap(tester, find.text('Надёжность'));
    expect(find.byType(ReliabilityScreen), findsOneWidget);
    expect(find.text(next), findsOneWidget);
    expect(find.textContaining('Принимает 6 из 10'), findsOneWidget);
    expect(find.text('+0,5'), findsOneWidget);
    expect(find.text('не считается'), findsNWidgets(2));
    await tap(tester, find.text('Отказ'));
    expect(find.byType(BookingScreen), findsOneWidget);
    navigator(tester).pop();
    await tester.pumpAndSettle();

    // Пауза началась, пока экран открыт.
    server.reliability = reliabilityJson(server, 'paused');
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.textContaining('Новые заявки снова придут'), findsOneWidget);
    expect(find.textContaining('счёт начнётся заново'), findsOneWidget);
  });

  group('клиент', () {
    Future<void> pause({bool isPaused = true}) async {
      server.masters.first['paused'] = isPaused;
      await catalog.load();
    }

    testWidgets('доля принятых и пауза на странице и в работе', (tester) async {
      await start(tester, isMaster: false);
      await pause(isPaused: false);
      final master = catalog.byId(server.masters.first['id'] as int)!;
      await push(tester, MasterScreen(master: master));
      expect(find.text('Принимает 9 из 10 заявок'), findsOneWidget);
      expect(
        tester.widget<AppButton>(button('Позвать мастера')).onPressed,
        isNotNull,
      );

      await pause();
      await tester.pumpAndSettle();
      expect(find.text('Сейчас не берёт новые заявки'), findsOneWidget);
      expect(find.textContaining('Ему можно написать'), findsOneWidget);
      expect(
        tester.widget<AppButton>(button('Позвать мастера')).onPressed,
        isNull,
      );
      expect(tester.widget<AppButton>(button('Написать')).onPressed, isNotNull);

      await push(tester, WorkScreen(master: master, work: master.works.first));
      expect(tester.widget<AppButton>(button('Хочу так же')).onPressed, isNull);
      navigator(tester).pop();
      await tester.pumpAndSettle();

      // Пауза кончилась: страницу открыли заново, каталог обновился сам.
      navigator(tester).pop();
      await tester.pumpAndSettle();
      server.masters.first['paused'] = false;
      await push(tester, MasterScreen(master: master));
      expect(
        tester.widget<AppButton>(button('Позвать мастера')).onPressed,
        isNotNull,
      );
    });

    testWidgets('пауза началась, пока заполняли заявку', (tester) async {
      await start(tester, isMaster: false);
      await push(tester, OrderScreen(master: catalog.masters!.first));
      expect(find.text('Что нужно сделать'), findsOneWidget);
      server.pausedUntil = DateTime.now().add(const Duration(days: 3));
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Что нужно сделать'), findsNothing);
      expect(find.text('Мастер сейчас не берёт новые заявки'), findsOneWidget);
      expect(find.textContaining('Записаться можно с'), findsOneWidget);
      expect(
        tester.widget<AppButton>(button('Отправить заявку')).onPressed,
        isNull,
      );
    });

    testWidgets('на карте видно, берёт ли заявки', (tester) async {
      await start(tester, isMaster: false);
      await pause();
      final master = catalog.masters!.firstWhere((master) => master.isPaused);
      await push(tester, Scaffold(body: MasterRow(master, onTap: () {})));
      expect(find.byType(AcceptsNote), findsOneWidget);
      expect(find.text('Сейчас не берёт новые заявки'), findsOneWidget);
    });

    test('«рядом» не поднимает тех, кто ниже', () async {
      server.masters.first['listGroup'] = 1;
      await catalog.load();
      final low = catalog.byId(server.masters.first['id'] as int)!;
      for (final from in [low.point ?? const LatLng(41.3, 69.2)]) {
        expect(sortNearby(catalog.masters!, from).last.id, low.id);
      }
    });
  });
}
