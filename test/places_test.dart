import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/app.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/auth.dart';
import 'package:usta/data/city.dart';
import 'package:usta/data/location.dart';
import 'package:usta/data/places.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/models/master.dart';
import 'package:usta/models/account.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/nearby.dart';
import 'package:usta/models/place.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/place/place_screen.dart';
import 'package:usta/screens/place/point_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/master_card.dart';
import 'package:usta/widgets/master_row.dart';

import 'fake_server.dart';

void main() {
  const chilanzar = LatLng(41.2756, 69.2034);
  const home = Place(
    title: 'Дом',
    address: 'Чиланзар, дом 12',
    details: 'подъезд 3',
    point: chilanzar,
  );
  const work = Place(title: 'Работа', address: 'Амира Темура, 1');

  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
    findLocation = () async => (point: chilanzar, accuracy: 10.0);
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(AppTextField, label),
        matching: find.byType(EditableText),
      ),
      text,
    );
    await tester.pumpAndSettle();
  }

  List<String> titles() => [for (final place in places.list) place.title];

  group('данные', () {
    test('места гостя переживают перезапуск и переезжают в аккаунт', () async {
      await places.add(home);
      await places.add(work);
      expect(server.requests, isNot(contains('POST /me/places')));
      await FakeServer.restart();
      expect(titles(), ['Работа', 'Дом']);
      expect(places.list.last.point, chilanzar);

      final chosen = places.current!;
      final login = await Auth.start(LoginProvider.phone, phone: '901234567');
      await session.signIn(login, FakeServer.code);
      await places.load();
      // Порядок прежний, выбранное осталось выбранным.
      expect(server.places.map((place) => place['title']), ['Работа', 'Дом']);
      expect(titles(), ['Работа', 'Дом']);
      expect(places.fresh(chosen)!.id, isPositive);
    });

    test('после выхода места аккаунта с устройства исчезают', () async {
      await server.signIn();
      await places.add(home);
      expect(titles(), ['Дом']);
      await session.signOut();
      expect(places.list, isEmpty);
      await FakeServer.restart();
      expect(places.list, isEmpty);
      expect(server.places, hasLength(1));
    });

    test('без связи место аккаунта видно, новое не теряется молча', () async {
      await server.signIn();
      await places.add(home);
      server.offline = true;
      await FakeServer.restart();
      await places.load();
      expect(places.current?.title, 'Дом');
      await expectLater(places.add(work), throwsA(isA<ApiException>()));
      expect(titles(), ['Дом']);
    });

    test('выбор виден сразу и уходит на сервер', () async {
      await server.signIn();
      await places.add(home);
      await places.add(work);
      places.choose(places.list.last);
      expect(titles(), ['Дом', 'Работа']);
      await pumpEventQueue();
      expect(server.places.first['title'], 'Дом');
    });

    test('чужое место не изменить', () async {
      await server.signIn();
      const other = Place(id: 777, address: 'Чужой дом');
      final notFound = throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'notFound'),
      );
      await expectLater(places.update(other), notFound);
      await expectLater(places.remove(other), notFound);
    });
  });

  group('мастера рядом', () {
    Master master(int id, double rating, LatLng? point) => Master(
      id: id,
      name: '$id',
      trades: const [Trade.plumber],
      rating: rating,
      reviewsCount: 100,
      district: '',
      priceFrom: 1,
      about: '',
      cover: '',
      collections: const [],
      works: const [],
      reviews: const [],
      point: point,
    );
    List<int> order(List<Master> masters, LatLng? from) => [
      for (final master in sortNearby(masters, from)) master.id,
    ];

    test('важны и близость, и рейтинг', () {
      final near = master(1, 4.6, const LatLng(41.28, 69.2));
      final nearBad = master(2, 2.5, const LatLng(41.28, 69.2));
      final middleBest = master(3, 4.9, const LatLng(41.3, 69.23));
      final far = master(4, 5, const LatLng(41.45, 69.4));
      expect(order([far, nearBad, middleBest, near], chilanzar), [1, 3, 2, 4]);
    });

    test('без места порядок сервера', () {
      expect(sortNearby(testMasters, null), testMasters);
    });

    test('мастер без точки остаётся в списке', () {
      final unknown = master(1, 5, null);
      expect(order([unknown], chilanzar), [1]);
      expect(masterDistance(unknown, chilanzar), isNull);
    });
  });

  testWidgets('выбор места: геолокация, адрес, шапка, расстояние, заявка', (
    tester,
  ) async {
    await start(tester);
    expect(find.textContaining(' км'), findsNothing);
    await tap(tester, find.text('Выбрать место'));
    expect(find.byType(PointScreen), findsOneWidget);
    // Пока карту не сдвинули, выбирать нечего.
    expect(
      tester
          .widget<AppButton>(
            find.widgetWithText(AppButton, 'Выбрать эту точку'),
          )
          .onPressed,
      isNull,
    );
    await tap(tester, find.text('Определить моё место'));
    await tap(tester, find.text('Выбрать эту точку'));
    await tap(tester, find.text('Сохранить'));
    expect(find.text('Напишите адрес'), findsOneWidget);
    await type(tester, 'Улица и дом', 'Чиланзар, дом 12');
    await type(tester, 'Подъезд, этаж, квартира', 'подъезд 3');
    await tap(tester, find.text('Сохранить'));
    expect(find.text('Дом'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(MasterCard, 'Алишер'),
        matching: find.textContaining(' км'),
      ),
      findsOneWidget,
    );

    await tap(tester, find.text('Жасур'));
    expect(find.textContaining('Дом'), findsWidgets);
    await tap(tester, find.text('Позвать мастера'));
    expect(find.text('Чиланзар, дом 12, подъезд 3'), findsOneWidget);
    expect(find.widgetWithText(AppTextField, 'Адрес'), findsNothing);
    await type(tester, 'Что нужно сделать', 'Течёт кран');
    await type(tester, 'Как вас зовут', 'Нигора');
    await tap(tester, find.byKey(ValueKey(FakeServer.day(1))));
    await tap(tester, find.text('9–12'));
    await tap(tester, find.text('Отправить заявку'));
    await tester.enterText(find.byType(EditableText), '901234567');
    await tap(tester, find.text('Получить код'));
    await tester.enterText(find.byType(EditableText), FakeServer.code);
    await tester.pumpAndSettle();
    expect(server.bookings.single['address'], 'Чиланзар, дом 12, подъезд 3');
    expect(server.bookings.single['point'], {
      'lat': chilanzar.latitude,
      'lng': chilanzar.longitude,
    });
    // Место гостя переехало в аккаунт.
    expect(server.places.single['title'], 'Дом');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('место неточное: говорим об этом и ждём, пока сдвинут карту', (
    tester,
  ) async {
    findLocation = () async => (point: chilanzar, accuracy: 2400.0);
    await start(tester);
    await tap(tester, find.text('Выбрать место'));
    await tap(tester, find.text('Определить моё место'));
    expect(find.textContaining('ошибка до 3 км'), findsOneWidget);
    AppButton pick() => tester.widget<AppButton>(
      find.widgetWithText(AppButton, 'Выбрать эту точку'),
    );
    expect(pick().onPressed, isNull);
    final map = tester.widget<AppMap>(find.byType(AppMap));
    expect(map.area, chilanzar);
    expect(map.areaRadius, 2400);
    await tester.drag(find.byType(AppMap), const Offset(80, 60));
    await tester.pumpAndSettle();
    expect(pick().onPressed, isNotNull);
  });

  testWidgets('город: карта переходит туда и открывается там потом', (
    tester,
  ) async {
    findLocation = () async => (point: chilanzar, accuracy: 50000.0);
    await start(tester);
    await tap(tester, find.text('Выбрать место'));
    AppMap map() => tester.widget<AppMap>(find.byType(AppMap));
    AppButton pick() => tester.widget<AppButton>(
      find.widgetWithText(AppButton, 'Выбрать эту точку'),
    );
    expect(map().center, City.tashkent.point);
    await tap(tester, find.text('Определить моё место'));
    expect(find.textContaining('Выберите свой город'), findsOneWidget);

    await tap(tester, find.text('Город'));
    await tap(tester, find.text('Фергана'));
    final center = map().controller!.camera.center;
    expect(center.latitude, closeTo(City.fergana.point.latitude, 0.001));
    expect(center.longitude, closeTo(City.fergana.point.longitude, 0.001));
    // Круг неточного места убрали, а середина города ещё не дом.
    expect(map().area, isNull);
    expect(pick().onPressed, isNull);
    await tester.drag(find.byType(AppMap), const Offset(80, 60));
    await tester.pumpAndSettle();
    expect(pick().onPressed, isNotNull);

    await FakeServer.restart();
    expect(homeCity.current, City.fergana);
    await tester.pumpWidget(const SizedBox());
    await start(tester);
    await tap(tester, find.text('Выбрать место'));
    expect(map().center, City.fergana.point);
  });

  for (final problem in LocationProblem.values) {
    testWidgets('геолокации нет ($problem): выбираем на карте сами', (
      tester,
    ) async {
      findLocation = () async => throw LocationException(problem);
      await start(tester);
      await tap(tester, find.text('Выбрать место'));
      await tap(tester, find.text('Определить моё место'));
      expect(find.textContaining('на карте сами'), findsOneWidget);
      await tester.drag(find.byType(AppMap), const Offset(80, 60));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Выбрать эту точку'));
      expect(find.byType(PlaceScreen), findsOneWidget);
      expect(find.text('Изменить точку'), findsOneWidget);
    });
  }

  testWidgets('место без карты: достаточно адреса', (tester) async {
    await start(tester);
    await tap(tester, find.text('Выбрать место'));
    await tap(tester, find.byTooltip('Назад'));
    await type(tester, 'Улица и дом', 'Чиланзар, дом 12');
    await tap(tester, find.text('Работа'));
    await tap(tester, find.text('Сохранить'));
    expect(places.current!.title, 'Работа');
    expect(places.current!.point, isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('список мест: выбрать другое, исправить, удалить', (
    tester,
  ) async {
    await server.signIn();
    await places.add(home);
    await places.add(work);
    await start(tester);
    await tap(tester, find.text('Работа'));
    await tap(tester, find.text('Дом'));
    expect(places.current!.title, 'Дом');

    await tap(tester, find.text('Дом'));
    await tap(tester, find.byTooltip('Изменить: Работа'));
    await tap(tester, find.text('Другое'));
    await type(tester, 'Название', 'Дача');
    await tap(tester, find.text('Сохранить'));
    expect(titles(), ['Дом', 'Дача']);
    await tap(tester, find.byTooltip('Изменить: Дача'));
    await tap(tester, find.text('Удалить место'));
    await tap(tester, find.widgetWithText(AppButton, 'Удалить место').last);
    expect(titles(), ['Дом']);
    expect(server.places, hasLength(1));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('мастера на карте', (tester) async {
    await places.add(home);
    await start(tester);
    await tap(tester, find.text('Все'));
    await tap(tester, find.text('На карте'));
    expect(find.byType(AppMap), findsOneWidget);
    expect(find.byType(MasterRow), findsNothing);
    await tester.tap(find.bySemanticsLabel('Бахтиёр'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MasterRow, 'Бахтиёр'), findsOneWidget);
  });

  group('адрес клиента глазами мастера', () {
    setUp(
      () => server.signIn(
        form: const MasterForm(
          trades: {Trade.plumber},
          experience: Experience.from1to3,
          fullName: 'Жасур',
          districts: 'Чиланзар',
          priceFrom: 150000,
          point: LatLng(41.3, 69.25),
        ),
      ),
    );

    testWidgets('до приёма район, после приёма адрес и маршрут', (
      tester,
    ) async {
      server.addBooking(toMe: true);
      await start(tester);
      await tap(tester, find.text('Записи').first);
      expect(find.textContaining('от вас'), findsOneWidget);
      await tap(tester, find.text('Завтра, 9–12'));
      expect(find.textContaining('Чиланзар, дом 12'), findsNothing);
      expect(find.text('Маршрут'), findsNothing);
      expect(find.byType(AppMap), findsOneWidget);

      await tap(tester, find.text('Принять'));
      await tap(tester, find.text('Принять').last);
      expect(find.textContaining('Чиланзар, дом 12'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tap(tester, find.text('Маршрут'));
      expect(
        '${server.opened.single}',
        'geo:41.2756,69.2034?q=41.2756,69.2034',
      );
    });

    testWidgets('после отмены места нет', (tester) async {
      server.addBooking(toMe: true, status: 'cancelled');
      await start(tester);
      await tap(tester, find.text('Записи').first);
      await tap(tester, find.text('Завтра, 9–12'));
      expect(find.byType(AppMap), findsNothing);
      expect(find.text('Адрес'), findsNothing);
    });
  });
}
