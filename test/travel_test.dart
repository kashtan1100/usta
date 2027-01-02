import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/places.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/place.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/travel.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/home/home_menu.dart';
import 'package:usta/screens/order/order_travel.dart';
import 'package:usta/screens/place/place_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/booking_card.dart';

import 'fake_server.dart';

/// Договор о проезде и оплата: заявка, цены по очереди, списание и возврат.
void main() {
  const form = MasterForm(
    trades: {Trade.plumber},
    experience: Experience.from1to3,
    fullName: 'Шерзод Каримов',
    districts: 'Чиланзар',
    priceFrom: 150000,
  );

  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
  });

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

  /// Открывает единственную запись.
  Future<void> openBooking(WidgetTester tester) async {
    await start(tester);
    await openTab(tester);
    // За верхний край: в середине карточки её кнопки.
    final card = find.byType(BookingCard);
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(card) + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(BookingScreen), findsOneWidget);
  }

  /// Записи обновляются сами раз в пять секунд. Сообщение за это время уйдёт.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  /// Числа в приложении с неразрывными пробелами.
  Finder text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        (widget.data ?? '')
            .replaceAll(RegExp('[\u00A0\u202F]'), ' ')
            .contains(value),
    description: 'текст «$value»',
  );

  Finder button(String label) =>
      find.ancestor(of: text(label), matching: find.byType(AppButton));

  Map<String, dynamic> addDeal({
    bool toMe = false,
    List<int> offers = const [],
    required List<String> actions,
    String level = 'outside',
  }) => server.addBooking(
    toMe: toMe,
    actions: actions,
    body: {
      'turn': actions.contains('accept') == toMe ? 'master' : 'client',
      'travel': FakeServer.travelJson(level: level, offers: offers),
    },
  );

  Future<void> openOrder(WidgetTester tester) async {
    await start(tester);
    await tap(tester, find.text('Жасур'));
    await tap(tester, find.text('Позвать мастера'));
  }

  const outside = {
    'level': 'outside',
    'negotiable': true,
    'distanceKm': 20,
    'beyondKm': 12,
    'suggestedPrice': 70000,
    'canPay': true,
  };

  Future<void> addPlace({LatLng? point = const LatLng(41.45, 69.2)}) =>
      places.add(Place(title: 'Дача', address: 'Кибрай, дом 3', point: point));

  Future<void> pickTime(WidgetTester tester) async {
    await tap(tester, find.byKey(ValueKey(FakeServer.day(1))));
    await tap(tester, find.text('9–12'));
  }

  group('заявка', () {
    testWidgets('за пределами зоны: плата видна до отправки', (tester) async {
      server.travel = {...outside};
      await addPlace();
      await openOrder(tester);
      expect(text('Дальше, чем ездит мастер'), findsOneWidget);
      expect(text('≈ 20 км, из них 12 км'), findsOneWidget);
      expect(text('≈ 70 000 сум'), findsOneWidget);
      expect(text('Как только вы оба согласитесь'), findsOneWidget);

      await pickTime(tester);
      expect(text('Сама заявка не закрепится'), findsOneWidget);
      expect(text('подтвердится сама'), findsNothing);
    });

    testWidgets('в зоне, чуть дальше и без зоны правила прежние', (
      tester,
    ) async {
      await addPlace();
      for (final (level, answer) in [
        ('inside', 'Мастер сюда выезжает'),
        ('near', 'Чуть дальше обычного'),
        (null, null),
      ]) {
        server.travel = {
          ...outside,
          'level': level,
          'negotiable': false,
          'suggestedPrice': null,
        };
        await openOrder(tester);
        expect(
          find.byType(OrderTravel),
          answer == null ? findsNothing : findsOneWidget,
        );
        if (answer != null) expect(text(answer), findsOneWidget);
        await pickTime(tester);
        expect(text('запись подтвердится сама'), findsOneWidget);
        expect(text('Сама заявка не закрепится'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('только свой район: дальше заявку не отправить', (
      tester,
    ) async {
      AppButton submit() =>
          tester.widget(find.widgetWithText(AppButton, 'Отправить заявку'));
      server.travel = {
        ...outside,
        'negotiable': false,
        'suggestedPrice': null,
        'onlyZone': true,
      };
      await addPlace();
      await openOrder(tester);
      expect(text('Мастер сюда не выезжает'), findsOneWidget);
      // И сразу под мастером, до всех полей.
      expect(text('даже за доплату'), findsOneWidget);
      expect(
        tester.getTopLeft(text('даже за доплату')).dy,
        lessThan(tester.getTopLeft(find.byType(TextField).first).dy),
      );
      expect(text('Цену назовёт мастер'), findsNothing);
      expect(submit().onPressed, isNull);
      await pickTime(tester);
      expect(text('Сама заявка не закрепится'), findsNothing);
      await tester.pumpWidget(const SizedBox());

      // Без точки просим её отметить, сервер такую заявку не примет.
      server.travel = {
        ...server.travel,
        'level': 'unknown',
        'distanceKm': null,
        'beyondKm': null,
      };
      await addPlace(point: null);
      await openOrder(tester);
      expect(text('покажем, выезжает ли он туда'), findsOneWidget);
      await pickTime(tester);
      await tester.enterText(find.byType(TextField).first, 'Кран');
      await tester.enterText(find.byType(TextField).last, 'Нигора');
      await tap(tester, find.text('Отправить заявку'));
      expect(text('Отметьте адрес на карте: мастер работает'), findsOneWidget);
      expect(server.bookings, isEmpty);
    });

    testWidgets('нет точки: предлагаем отметить', (tester) async {
      server.travel = {
        ...outside,
        'level': 'unknown',
        'distanceKm': null,
        'beyondKm': null,
        'suggestedPrice': null,
      };
      await addPlace(point: null);
      await openOrder(tester);
      expect(text('Адрес не отмечен на карте'), findsOneWidget);
      await tap(tester, find.text('Отметить на карте'));
      expect(find.byType(PlaceScreen), findsOneWidget);
    });

    testWidgets('оплата не подключена: про цену не обещаем', (tester) async {
      server.travel = {...outside, 'canPay': false};
      await addPlace();
      await openOrder(tester);
      expect(text('Оплата проезда пока не подключена'), findsOneWidget);
      expect(text('70 000'), findsNothing);
    });

    testWidgets('дорогу узнать не вышло: не обещаем, что закрепится', (
      tester,
    ) async {
      await addPlace();
      await start(tester);
      await tap(tester, find.text('Жасур'));
      server.failTravel = true;
      await tap(tester, find.text('Позвать мастера'));
      await pickTime(tester);
      expect(text('Мастер ответит до'), findsOneWidget);
      expect(text('подтвердится сама'), findsNothing);
    });
  });

  group('мастер', () {
    testWidgets('называет цену: подсказка, пределы, отправка', (tester) async {
      await server.signIn(form: form);
      final booking = addDeal(
        toMe: true,
        actions: ['accept', 'offer', 'decline'],
      );
      await openBooking(tester);
      // Себя на карте мастер не отметил: считаем от середины его зоны.
      expect(text('≈ 20 км от центра вашей зоны'), findsOneWidget);
      expect(text('За вашей зоной, дальше на 12 км'), findsOneWidget);
      expect(text('Потом заявка закрепится'), findsNothing);
      expect(text('Сама заявка не закрепится'), findsOneWidget);
      expect(text('когда запись подтвердится'), findsOneWidget);

      await tap(tester, button('Назвать цену'));
      expect(text('70 000'), findsWidgets);
      expect(text('Можно от 10 000 сум до 500 000 сум'), findsOneWidget);

      // Сервер не принял: пределы видны у поля, форма не закрылась.
      await tester.enterText(find.byType(TextField), '5000');
      await tap(tester, button('Предложить цену'));
      expect(text('Можно от 10 000 сум до 500 000 сум'), findsNWidgets(2));
      await tester.enterText(find.byType(TextField), '');
      await tap(tester, button('Предложить цену'));
      expect(find.text('Укажите цену'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '50000');
      await tap(tester, button('Предложить цену'));
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Цена отправлена'), findsOneWidget);
      expect(booking['travel']['price'], 50000);
      expect(server.bodies.last, {
        'price': 50000,
        'hours': [9],
      });
      expect(text('Ждём ответа клиента'), findsOneWidget);
      expect(text('Клиент ответит до'), findsOneWidget);
      expect(button('Назвать цену'), findsNothing);
      // Отказать можно и вне очереди.
      expect(find.text('Отказать'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('принимает без доплаты только после вопроса', (tester) async {
      await server.signIn(form: form);
      final booking = addDeal(
        toMe: true,
        actions: ['accept', 'offer', 'decline'],
      );
      await openBooking(tester);
      await tap(tester, button('Без доплаты'));
      expect(text('не оплатят'), findsOneWidget);
      // Закрыли панель: ничего не случилось.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(booking['status'], 'pending');
      await tap(tester, button('Без доплаты'));
      await tap(tester, button('Принять'));
      expect(booking['status'], 'accepted');
      expect(server.bodies.last, {
        'hours': [9],
      });
      expect(find.text('Заявка принята'), findsOneWidget);
      expect(find.text('Без доплаты'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('принимает цену клиента: сказано, что спишется сразу', (
      tester,
    ) async {
      await server.signIn(form: form);
      final booking = addDeal(
        toMe: true,
        offers: [50000, 30000],
        actions: ['accept', 'offer', 'decline'],
      );
      await openBooking(tester);
      expect(text('Клиент уже согласен на списание'), findsOneWidget);
      expect(text('Осталось предложений на двоих: 4'), findsOneWidget);
      // Кто что предлагал.
      expect(text('Вы, '), findsOneWidget);
      expect(text('Клиент, '), findsOneWidget);
      await tap(tester, button('Принять 30 000 сум'));
      expect(text('30 000 сум сразу спишутся у клиента'), findsOneWidget);
      await tap(tester, button('Принять').last);
      expect(server.bodies.last, {
        'price': 30000,
        'hours': [9],
      });
      expect(booking['status'], 'accepted');
      expect(find.text('Клиент оплатил проезд, запись ваша'), findsOneWidget);
      expect(find.text('Тестовая оплата'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('оплата у клиента не прошла: «принята» не говорим', (
      tester,
    ) async {
      await server.signIn(form: form);
      server.failPayment = true;
      addDeal(
        toMe: true,
        offers: [50000, 30000],
        actions: ['accept', 'offer', 'decline'],
      );
      await openBooking(tester);
      await tap(tester, button('Принять 30 000 сум'));
      await tap(tester, button('Принять').last);
      expect(find.text('Заявка принята'), findsNothing);
      expect(text('оплата у клиента не прошла'), findsOneWidget);
      expect(find.text('Ждёт оплаты'), findsOneWidget);
      expect(find.byType(AppBottomBar), findsNothing);
      await wait(tester);
    });

    testWidgets('в списке: новые отдельно от тех, где ждём клиента', (
      tester,
    ) async {
      await server.signIn(form: form);
      server.addBooking(toMe: true, hour: 12);
      addDeal(toMe: true, actions: ['accept', 'offer', 'decline']);
      addDeal(toMe: true, offers: [50000], actions: ['decline']);
      await start(tester);
      await openTab(tester);
      expect(find.text('Ко мне, 2'), findsOneWidget);
      expect(find.text('Новые заявки'), findsOneWidget);
      expect(find.text('Ждут ответа'), findsOneWidget);
      expect(find.byType(BookingCard), findsNWidgets(3));
      expect(text('Проезд: 50 000 сум'), findsOneWidget);
      // У обычной «Принять», у дальней «Назвать цену», у третьей ничего.
      expect(button('Принять'), findsOneWidget);
      expect(button('Назвать цену'), findsOneWidget);
      expect(find.text('Отказать'), findsNWidgets(2));
    });

    testWidgets('оплаты нет: остаётся принять или отказать', (tester) async {
      await server.signIn(form: form);
      addDeal(toMe: true, actions: ['accept', 'decline']);
      await openBooking(tester);
      expect(button('Назвать цену'), findsNothing);
      expect(
        tester.widget<AppButton>(button('Без доплаты')).kind,
        AppButtonKind.primary,
      );
    });
  });

  group('клиент', () {
    testWidgets('соглашается: сумма до списания, потом «Оплачено»', (
      tester,
    ) async {
      await server.signIn();
      final booking = addDeal(
        offers: [50000],
        actions: ['accept', 'offer', 'cancel'],
      );
      await start(tester);
      await openTab(tester);
      expect(find.text('Нужно ваше действие'), findsOneWidget);
      expect(find.text('Ждёт вас'), findsOneWidget);
      // За верхний край: в середине карточки её кнопки.
      final card = find.byType(BookingCard);
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(card) + const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('Цену назвал мастер'), findsOneWidget);

      await tap(tester, button('Оплатить 50 000 сум'));
      expect(text('Оплатить 50 000 сум за проезд?'), findsOneWidget);
      await tap(tester, button('Назад'));
      expect(booking['status'], 'pending');
      await tap(tester, button('Оплатить 50 000 сум'));
      await tap(tester, button('Оплатить 50 000 сум').last);
      expect(server.bodies.last, {'price': 50000});
      expect(booking['status'], 'accepted');
      expect(find.text('Оплачено, запись подтверждена'), findsOneWidget);
      expect(find.text('Проезд оплачен'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('своя цена: сказано про списание, ту же не отправить', (
      tester,
    ) async {
      await server.signIn();
      addDeal(offers: [50000], actions: ['accept', 'offer', 'cancel']);
      await openBooking(tester);
      await tap(tester, button('Своя цена'));
      expect(text('вы соглашаетесь на списание'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '50000');
      await tap(tester, button('Предложить цену'));
      expect(text('Эту цену уже назвали'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '30000');
      await tester.pumpAndSettle();
      expect(text('30 000 сум спишутся сразу'), findsOneWidget);
      await tap(tester, button('Предложить цену'));
      expect(server.bodies.last, {'price': 30000, 'agreeToPay': true});
      expect(text('Вы согласны на списание'), findsOneWidget);
      expect(find.text('Вы назвали эту цену'), findsOneWidget);
      expect(text('Мастер ответит до'), findsOneWidget);
      expect(text('подтвердится сама'), findsNothing);
      await wait(tester);
    });

    testWidgets('оплата не прошла, повтор прошёл', (tester) async {
      await server.signIn();
      server.failPayment = true;
      final booking = addDeal(
        offers: [50013],
        actions: ['accept', 'offer', 'cancel'],
      );
      await openBooking(tester);
      await tap(tester, button('Оплатить 50 013 сум'));
      await tap(tester, button('Оплатить 50 013 сум').last);
      expect(find.text('Оплата не прошла, деньги не списаны'), findsOneWidget);
      expect(find.text('Ждёт оплаты'), findsOneWidget);
      expect(text('Оплатите до'), findsOneWidget);
      expect(text('Без оплаты заявка закроется'), findsOneWidget);
      expect(booking['status'], 'pending');

      server.failPayment = false;
      await tap(tester, button('Повторить оплату'));
      // Перед каждым списанием сумма видна.
      await tap(tester, button('Оплатить 50 013 сум'));
      expect(booking['status'], 'accepted');
      expect(find.text('Проезд оплачен'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('пока читал вопрос, цену поменяли', (tester) async {
      await server.signIn();
      final booking = addDeal(
        offers: [50000],
        actions: ['accept', 'offer', 'cancel'],
      );
      await openBooking(tester);
      await tap(tester, button('Оплатить 50 000 сум'));
      booking['travel'] = FakeServer.travelJson(offers: [50000, 30000, 45000]);
      await bookings.load();
      await tester.pumpAndSettle();
      await tap(tester, button('Оплатить 50 000 сум').last);
      // Отправили то, что человек видел, и ничего не списали.
      expect(server.bodies.last, {'price': 50000});
      expect(booking['status'], 'pending');
      expect(text('Цена уже другая'), findsOneWidget);
      expect(button('Оплатить 45 000 сум'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('отказы понятны, и запись сразу свежая', (tester) async {
      await server.signIn();
      final booking = addDeal(
        offers: [50000],
        actions: ['accept', 'offer', 'cancel'],
      );
      await openBooking(tester);
      for (final (code, message) in [
        ('notYourTurn', 'Сейчас ждём ответа другой стороны'),
        ('offersLimit', 'Больше цену предложить нельзя'),
        ('paymentBusy', 'Оплата ещё идёт'),
        ('paymentUnavailable', 'Оплата пока не подключена'),
      ]) {
        await tap(tester, button('Своя цена'));
        await tester.enterText(find.byType(TextField), '30000');
        server.failWith = code;
        await tap(tester, button('Предложить цену'));
        expect(find.byType(TextField), findsNothing, reason: code);
        expect(text(message), findsOneWidget, reason: code);
        await wait(tester);
      }

      // Время вышло: кнопок ответа больше нет.
      server.failWith = 'requestExpired';
      await tap(tester, button('Оплатить 50 000 сум'));
      booking.addAll({
        'status': 'expired',
        'turn': null,
        'actions': <String>[],
      });
      await tap(tester, button('Оплатить 50 000 сум').last);
      expect(
        find.text('Время на ответ вышло, и заявка закрылась'),
        findsOneWidget,
      );
      expect(find.text('Без ответа'), findsOneWidget);
      expect(button('Оплатить'), findsNothing);
      await wait(tester);
    });

    testWidgets('нет связи: форма цены не закрывается', (tester) async {
      await server.signIn();
      addDeal(offers: [50000], actions: ['accept', 'offer', 'cancel']);
      await openBooking(tester);
      await tap(tester, button('Своя цена'));
      await tester.enterText(find.byType(TextField), '30000');
      server.offline = true;
      await tap(tester, button('Предложить цену'));
      expect(find.text('Нет связи с сервером'), findsOneWidget);
      server.offline = false;
      await tap(tester, button('Предложить цену'));
      expect(find.text('Цена отправлена'), findsOneWidget);
      await wait(tester);
    });

    for (final (name, left, question, message) in [
      (
        'вовремя: вернутся',
        const Duration(hours: 5),
        '50 000 сум за проезд вернутся вам',
        'Запись отменена, деньги возвращаются',
      ),
      (
        'поздно: не вернутся',
        const Duration(minutes: -5),
        '50 000 сум за проезд не вернутся',
        'Запись отменена, плата за проезд осталась мастеру',
      ),
    ]) {
      testWidgets('отмена $name', (tester) async {
        await server.signIn();
        server.addBooking(
          status: 'accepted',
          body: {
            'travel': FakeServer.travelJson(
              offers: [50000],
              agreed: true,
              payment: 'paid',
              refundUntil: DateTime.now().add(left),
            ),
          },
        );
        await openBooking(tester);
        await tap(tester, button('Отменить запись'));
        expect(text(question), findsOneWidget);
        await tap(tester, button('Отменить запись').last);
        expect(find.text(message), findsOneWidget);
        await wait(tester);
      });
    }

    testWidgets('срок возврата вышел, пока вопрос открыт', (tester) async {
      await server.signIn();
      final booking = server.addBooking(status: 'accepted');
      Future<void> refundIn(Duration left) async {
        booking['travel'] = FakeServer.travelJson(
          offers: [50000],
          agreed: true,
          payment: 'paid',
          refundUntil: DateTime.now().add(left),
        );
        await bookings.load();
        await tester.pumpAndSettle();
      }

      await openBooking(tester);
      await refundIn(const Duration(hours: 1));
      await tap(tester, button('Отменить запись'));
      await refundIn(const Duration(minutes: -1));
      await tap(tester, button('Отменить запись').last);
      expect(booking['status'], 'accepted');
      expect(text('не вернутся'), findsWidgets);
      await tap(tester, button('Отменить запись').last);
      expect(booking['status'], 'cancelled');
      await wait(tester);
    });
  });

  testWidgets('каждое состояние оплаты объяснено обеим сторонам', (
    tester,
  ) async {
    await server.signIn(form: form);
    for (final toMe in [false, true]) {
      for (final (payment, status, title) in [
        ('charging', 'pending', 'Списываем деньги'),
        ('charging', 'expired', 'Списываем деньги'),
        ('failed', 'pending', 'Оплата не прошла'),
        ('failed', 'expired', 'Оплата не прошла'),
        ('paid', 'accepted', 'Проезд оплачен'),
        ('disputed', 'no_show', 'Плата ждёт решения спора'),
        // Работа идёт или закончена: проезд стоит строкой в общем счёте.
        ('released', 'done', 'плата мастера'),
        ('refunding', 'cancelled', 'Возвращаем деньги'),
        ('refunded', 'cancelled', 'Деньги вернули'),
      ]) {
        server.bookings.clear();
        server.addBooking(
          toMe: toMe,
          status: status,
          actions: [],
          body: {
            'travel': FakeServer.travelJson(
              offers: [50000],
              agreed: true,
              payment: payment,
              refundUntil: payment == 'paid'
                  ? DateTime.now().add(const Duration(hours: 5))
                  : null,
            ),
          },
        );
        bookings.reset();
        await start(tester);
        await bookings.load();
        final Booking booking = bookings.list!.single;
        expect(booking.travel!.payment!.status.name, payment);
        await tester.pumpWidget(const SizedBox());
        rootBundle.clear();
        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .push(
              MaterialPageRoute<void>(builder: (_) => BookingScreen(booking)),
            );
        await tester.pumpAndSettle();
        final reason = '$payment, $status, toMe: $toMe';
        expect(text(title), findsWidgets, reason: reason);
        expect(find.text('Тестовая оплата'), findsOneWidget, reason: reason);
        expect(text('travel.'), findsNothing, reason: reason);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  test('незнакомое состояние оплаты не ломает список', () async {
    await server.signIn();
    server.addBooking(
      status: 'accepted',
      body: {
        'travel': FakeServer.travelJson(
          offers: [50000],
          agreed: true,
          payment: 'будущее',
        ),
      },
    );
    await bookings.load();
    expect(bookings.list!.single.travel!.payment, isNull);
    expect(bookings.list!.single.travel!.price, 50000);
    expect(PaymentStatus.values, hasLength(7));
  });
}
