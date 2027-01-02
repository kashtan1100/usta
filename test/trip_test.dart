import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/location.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/trip.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/booking/place_map_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/booking_card.dart';

import 'fake_server.dart';

/// Мастер решает, ехать ли: сколько до клиента, его ли это зона, по пути ли.
void main() {
  // Примерная точка клиента в тестовом сервере: 41.28, 69.2.
  const area = LatLng(41.28, 69.2);
  const home = LatLng(41.3, 69.25);

  late FakeServer server;

  Future<void> signIn({LatLng? point = home}) => server.signIn(
    form: MasterForm(
      trades: const {Trade.plumber},
      experience: Experience.from1to3,
      fullName: 'Жасур',
      districts: 'Чиланзар',
      priceFrom: 150000,
      point: point,
    ),
  );

  setUp(() async => server = await FakeServer.install());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        (widget.data ?? '')
            .replaceAll(RegExp('[\u00A0\u202F]'), ' ')
            .contains(value),
    description: 'текст «$value»',
  );

  Future<void> openList(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Записи').first);
  }

  Future<void> openBooking(WidgetTester tester) async {
    final card = find.byType(BookingCard).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(card) + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(BookingScreen), findsOneWidget);
  }

  Future<void> openMap(WidgetTester tester) async {
    await tap(tester, find.bySemanticsLabel('Открыть карту'));
    expect(find.byType(PlaceMapScreen), findsOneWidget);
  }

  AppMap map(WidgetTester tester) => tester.widget(find.byType(AppMap));

  group('расчёт', () {
    test('время в пути: с запасом, кругло и растёт с расстоянием', () {
      expect(driveMinutes(0), 5);
      expect(driveMinutes(5), 25);
      expect(driveMinutes(10), 40);
      var last = 0;
      for (var km = 0; km < 300; km++) {
        final minutes = driveMinutes(km.toDouble());
        expect(minutes % 5, 0);
        expect(minutes, greaterThanOrEqualTo(last));
        last = minutes;
      }
    });

    Future<Booking> load(int id) async {
      await bookings.load();
      return bookings.byId(id)!;
    }

    test('от мастера, без его места от середины зоны, иначе никак', () async {
      await signIn();
      server
        ..addBooking(toMe: true, body: {'travel': FakeServer.travelJson()})
        ..addBooking(toMe: true)
        ..addBooking(toMe: true, status: 'cancelled')
        ..addBooking();
      final deal = await load(1);
      expect(tripTo(deal, home)!.fromZone, isFalse);
      expect(tripTo(deal, home)!.km, closeTo(4.7, 0.3));
      expect(tripTo(deal, null)!.fromZone, isTrue);
      expect(tripTo(deal, null)!.km, 20);
      expect(tripTo(await load(2), null), isNull);
      expect(tripTo(await load(3), home), isNull, reason: 'отменена');
      expect(tripTo(await load(4), home), isNull, reason: 'записался я');
    });

    test('записи дня: только мои, принятые и этого дня', () async {
      await signIn();
      server
        ..addBooking(toMe: true)
        ..addBooking(toMe: true, hour: 15, status: 'accepted')
        ..addBooking(toMe: true, hour: 12, status: 'accepted')
        ..addBooking(toMe: true, hour: 18)
        ..addBooking(toMe: true, hour: 18, days: 2, status: 'accepted')
        ..addBooking(toMe: true, hour: 18, status: 'cancelled')
        ..addBooking(hour: 18, status: 'accepted')
        ..addMoving(toMe: true);
      final visits = dayVisits(await load(1), bookings.list!);
      expect(visits.map((visit) => visit.starts.toUtc().hour), [7, 10]);
      expect(dayVisits(await load(8), bookings.list!), isEmpty);
    });
  });

  testWidgets('до ответа: видно в списке, в записи сразу и на большой карте', (
    tester,
  ) async {
    await signIn();
    server.addBooking(
      toMe: true,
      body: {'travel': FakeServer.travelJson(level: 'inside')},
    );
    await openList(tester);
    expect(
      text('≈ 5 км от вас, примерно 25 мин в пути\nВ вашей зоне'),
      findsOneWidget,
    );

    await openBooking(tester);
    // Без прокрутки: карта вся на первом экране.
    expect(tester.getBottomLeft(find.byType(AppMap)).dy, lessThan(650));
    expect(map(tester).interactive, isFalse);
    expect(map(tester).area, area);
    expect(
      find.text('Точный адрес откроется, когда вы примете заявку'), //
      findsOneWidget,
    );

    await openMap(tester);
    expect(map(tester).interactive, isTrue);
    expect(map(tester).area, area);
    expect(find.bySemanticsLabel('Вы'), findsOneWidget);
    expect(find.text('В вашей зоне'), findsOneWidget);
    expect(text('Время примерное'), findsOneWidget);
    // Ничего точного: ни булавки, ни адреса, ни маршрута.
    expect(map(tester).markers.any((marker) => marker.isPin), isFalse);
    expect(text('дом 12'), findsNothing);
    expect(find.text('Маршрут'), findsNothing);
  });

  testWidgets('в панели ответа видно, сколько ехать', (tester) async {
    await signIn();
    server.addBooking(toMe: true);
    await openList(tester);
    await tap(tester, find.text('Принять'));
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: text('≈ 5 км от вас'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('другие записи дня: на карте только время', (tester) async {
    await signIn();
    server
      ..addBooking(toMe: true)
      ..addBooking(
        toMe: true,
        hour: 12,
        status: 'accepted',
        body: {
          'clientName': 'Тимур',
          'point': {'lat': 41.29, 'lng': 69.21},
          'address': 'Амира Темура, 1',
        },
      )
      ..addBooking(
        toMe: true,
        hour: 15,
        status: 'accepted',
        body: {'point': null},
      );
    await openList(tester);
    await openBooking(tester);
    await openMap(tester);
    expect(find.bySemanticsLabel('Другая запись, 12–15'), findsOneWidget);
    expect(find.text('В этот день вы уже едете: 12–15, 15–18'), findsOneWidget);
    expect(
      text('Ближайшая запись к этому месту: 12–15, ≈ 1 км. Не на карте: 15–18'),
      findsOneWidget,
    );
    expect(text('Тимур'), findsNothing);
    expect(text('Амира Темура'), findsNothing);
  });

  testWidgets('приняли, пока карта открыта: адрес, точка и маршрут', (
    tester,
  ) async {
    await signIn();
    final booking = server.addBooking(toMe: true);
    await openList(tester);
    await openBooking(tester);
    await openMap(tester);
    booking.addAll({
      'status': 'accepted',
      'address': 'Чиланзар, дом 12',
      'point': FakeServer.exactPoint,
      'area': null,
    });
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Чиланзар, дом 12'), findsOneWidget);
    expect(map(tester).area, isNull);
    expect(map(tester).markers.last.isPin, isTrue);
    await tap(tester, find.text('Маршрут'));
    expect('${server.opened.single}', startsWith('geo:41.2756,69.2034'));

    // Клиент отменил: места больше нет.
    booking.addAll({'status': 'cancelled', 'address': '', 'point': null});
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(text('место больше не видно'), findsOneWidget);
    expect(find.text('Маршрут'), findsNothing);
  });

  testWidgets('без точки клиента: понятный текст, а не пустота', (
    tester,
  ) async {
    await signIn();
    server.addBooking(
      toMe: true,
      body: {
        'area': null,
        'travel': FakeServer.travelJson(level: 'unknown'),
      },
    );
    await openList(tester);
    expect(find.text('Адрес не отмечен на карте'), findsOneWidget);
    await openBooking(tester);
    expect(text('Клиент не отметил адрес на карте'), findsOneWidget);
    expect(text('за пределами вашей зоны'), findsNothing);
    expect(find.byType(AppMap), findsNothing);

    server.bookings.single.addAll({
      'status': 'accepted',
      'address': 'Чиланзар, дом 12',
    });
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(text('ориентируйтесь по адресу'), findsOneWidget);
    expect(find.text('Маршрут'), findsNothing);
  });

  testWidgets('за зоной: насколько дальше и сколько за проезд', (tester) async {
    await signIn();
    server.addBooking(
      toMe: true,
      actions: ['accept', 'offer', 'decline'],
      body: {'travel': FakeServer.travelJson()},
    );
    await openList(tester);
    expect(text('За вашей зоной, дальше на 12 км'), findsOneWidget);
    expect(text('Примерная плата за проезд: 70 000 сум'), findsOneWidget);
    await openBooking(tester);
    expect(text('За вашей зоной, дальше на 12 км'), findsOneWidget);
    expect(text('Примерная плата за проезд: 70 000 сум'), findsOneWidget);
    // Второе расстояние, от середины зоны, не показываем.
    expect(text('20 км'), findsNothing);
  });

  testWidgets('мастера на карте нет: просим отметить, место клиента видно', (
    tester,
  ) async {
    await signIn(point: null);
    server.addBooking(toMe: true);
    await openList(tester);
    await openBooking(tester);
    expect(text('Отметьте себя на карте в кабинете'), findsOneWidget);
    await openMap(tester);
    expect(find.bySemanticsLabel('Вы'), findsNothing);

    // Не вышло: говорим. Потом вышло, и считаем отсюда.
    findLocation = () async =>
        throw const LocationException(LocationProblem.denied);
    await tap(tester, find.text('Определить моё место'));
    expect(text('Не получилось узнать, где вы'), findsOneWidget);
    findLocation = () async =>
        (point: const LatLng(41.37, 69.2), accuracy: 9.0);
    await tap(tester, find.text('Определить моё место'));
    expect(text('≈ 10 км от вас'), findsOneWidget);
    expect(text('где вы сейчас'), findsOneWidget);
    expect(find.bySemanticsLabel('Вы'), findsOneWidget);
    expect(server.bodies, isEmpty, reason: 'место никуда не отправляем');
  });

  testWidgets('подбирают другое время: район тоже виден', (tester) async {
    await signIn();
    server.addMoving(toMe: true, turn: 'master');
    await openList(tester);
    await bookings.load();
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => BookingScreen(bookings.list!.single),
          ),
        );
    await tester.pumpAndSettle();
    await openMap(tester);
    expect(find.text('Куда ехать'), findsOneWidget);
    expect(map(tester).area, area);
  });
}
