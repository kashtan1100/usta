import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/app.dart';
import 'package:usta/data/city.dart';
import 'package:usta/data/places.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/data/zones.dart';
import 'package:usta/models/master.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/place.dart';
import 'package:usta/models/search.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/travel_zone.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/profile/profile_screen.dart';
import 'package:usta/screens/zone/km_steps.dart';
import 'package:usta/screens/zone/zone_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/master_card.dart';

import 'fake_server.dart';

void main() {
  const chilanzar = LatLng(41.28, 69.2);

  /// На столько километров севернее.
  LatLng north(LatLng from, double km) =>
      const Haversine().offset(from, km * 1000, 0);

  group('уровень точки', () {
    const zone = TravelZone(
      circles: [ZoneCircle(center: chilanzar, radiusKm: 5)],
      nearKm: 3,
    );

    test('край круга и край пояса, как на сервере', () {
      expect(zone.levelAt(chilanzar), TravelLevel.inside);
      expect(zone.levelAt(north(chilanzar, 4.999)), TravelLevel.inside);
      expect(zone.levelAt(north(chilanzar, 5.001)), TravelLevel.near);
      expect(zone.levelAt(north(chilanzar, 7.999)), TravelLevel.near);
      expect(zone.levelAt(north(chilanzar, 8.001)), TravelLevel.outside);
      // Радиус Земли тот же, что в server/lib/zones.dart: 6378,137 км.
      expect(
        zoneKilometers(const LatLng(41, 69), const LatLng(42, 69)),
        closeTo(111.3195, 0.0001),
      );
    });

    test('лучший по всем кругам, а не ближайший по середине', () {
      final far = north(chilanzar, 30);
      final two = TravelZone(
        circles: [
          ...zone.circles,
          ZoneCircle(center: far, radiusKm: 20),
        ],
      );
      expect(two.levelAt(north(chilanzar, 11)), TravelLevel.inside);
      expect(two.levelAt(north(chilanzar, 7)), TravelLevel.outside);
    });

    test('без зоны, без точки, без пояса', () {
      expect(const TravelZone(nearKm: 3).levelAt(chilanzar), isNull);
      expect(const TravelZone().comesTo(chilanzar), isTrue);
      expect(zone.levelAt(null), TravelLevel.unknown);
      expect(TravelLevel.unknown.isNegotiable, isTrue);
      expect(TravelLevel.near.isNegotiable, isFalse);
      expect(
        zone.copyWith(nearKm: 0).levelAt(north(chilanzar, 5.5)),
        TravelLevel.outside,
      );
    });
  });

  test('положения ползунка', () {
    final steps = kmSteps(1, 100);
    expect(steps.first, 1);
    expect(steps.last, 100);
    expect(steps, containsAll(<double>[1.5, 9.5, 10, 11, 30, 35]));
    expect([...steps]..sort(), steps);
    expect(steps[nearestStep(steps, 7.3)], 7.5);
    expect(kmSteps(0, 50).first, 0);
  });

  test('фильтр «Выезжает ко мне»: без зоны тоже подходит', () {
    Master master(int id, TravelZone zone) {
      final base = testMasters[id];
      return Master(
        id: base.id,
        name: base.name,
        trades: base.trades,
        rating: base.rating,
        district: base.district,
        priceFrom: base.priceFrom,
        reviewsCount: base.reviewsCount,
        about: base.about,
        cover: base.cover,
        collections: base.collections,
        works: base.works,
        reviews: base.reviews,
        zone: zone,
      );
    }

    TravelZone around(LatLng center) => TravelZone(
      circles: [ZoneCircle(center: center, radiusKm: 5)],
      nearKm: 2,
    );
    final masters = [
      master(0, const TravelZone()),
      master(1, around(chilanzar)),
      master(2, around(north(chilanzar, 6))),
      master(3, around(north(chilanzar, 20))),
    ];
    List<int> found(LatLng? place) => [
      for (final item in SearchResults.find(
        masters,
        query: '',
        filters: const SearchFilters(comesToMe: true),
        tradeLabel: (trade) => trade.name,
        place: place,
      ).masters)
        masters.indexOf(item.master),
    ];
    expect(found(chilanzar), [0, 1, 2]);
    expect(found(null), [0, 1, 2, 3]);
  });

  group('в приложении', () {
    late FakeServer server;

    setUp(() async {
      server = await FakeServer.install();
      await server.signIn(
        form: const MasterForm(
          trades: {Trade.plumber},
          experience: Experience.from1to3,
          fullName: 'Шерзод Каримов',
          districts: 'Чиланзар',
          priceFrom: 150000,
          point: LatLng(41.2756, 69.2034),
        ),
      );
    });

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> start(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      rootBundle.clear();
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester) async {
      await start(tester);
      await tap(tester, find.text('Профиль'));
      await tap(tester, find.text('Куда выезжаю'));
      expect(find.byType(ZoneScreen), findsOneWidget);
    }

    AppZoneMap map(WidgetTester tester) =>
        tester.widget(find.byType(AppZoneMap));
    AppMapCircle circle(WidgetTester tester, [int index = 0]) =>
        map(tester).zone.circles[index];

    void oneCircle() => server.zones = {
      'zones': [
        {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
      ],
      'nearKm': 3,
    };

    testWidgets('первый круг у точки мастера, сохранить и открыть снова', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Сейчас вы едете куда угодно'), findsOneWidget);
      await tap(tester, find.text('Отметить зону'));
      // Середина сразу такая, какой её запомнит сервер.
      expect(circle(tester), const AppMapCircle(chilanzar, 5000));
      await tap(tester, find.byTooltip('Езжу на: Больше'));
      await tap(tester, find.byTooltip('Чуть дальше: Больше'));
      await tap(tester, find.text('Сохранить'));
      expect(server.zones, {
        'zones': [
          {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5.5},
        ],
        'nearKm': 0.5,
        'onlyZone': false,
      });
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Назад'));
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(
        find.text('В радиусе 5,5 км, чуть дальше ещё 0,5 км'),
        findsOneWidget,
      );
      await tap(tester, find.text('Куда выезжаю'));
      expect(circle(tester).radius, 5500);
    });

    testWidgets('выбрал город: первый круг там, а не у точки мастера', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, find.text('Город'));
      await tap(tester, find.text('Фергана'));
      await tap(tester, find.text('Отметить зону'));
      expect(circle(tester).center, zoneCenter(City.fergana.point));
    });

    testWidgets('круг тащат за середину и за край, карта стоит', (
      tester,
    ) async {
      oneCircle();
      await open(tester);
      final camera = map(tester).controller!.camera;

      await tester.drag(
        find.byKey(const ValueKey('move')),
        const Offset(0, -80),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      final moved = circle(tester).center;
      expect(moved.latitude, greaterThan(41.3));
      expect(moved.longitude, 69.2);
      expect(moved, zoneCenter(moved));

      await tester.drag(
        find.byKey(const ValueKey('resize')),
        const Offset(-40, 0),
      );
      await tester.pumpAndSettle();
      expect(circle(tester).radius, inInclusiveRange(1000, 4500));
      expect(circle(tester).center, moved);

      // Сжали до упора: меньше, чем разрешает сервер, не станет.
      await tester.drag(
        find.byKey(const ValueKey('resize')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(circle(tester).radius, greaterThanOrEqualTo(1000));
      final after = map(tester).controller!.camera;
      expect((after.center, after.zoom), (camera.center, camera.zoom));
    });

    testWidgets('с клавиатуры тоже', (tester) async {
      oneCircle();
      await open(tester);
      Focus.of(
        tester.element(
          find.descendant(
            of: find.byKey(const ValueKey('move')),
            matching: find.byType(MouseRegion),
          ),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(circle(tester).center, const LatLng(41.27, 69.21));
    });

    testWidgets('несколько кругов: предел, выбор на карте, удаление', (
      tester,
    ) async {
      oneCircle();
      await open(tester);
      for (var i = 0; i < 4; i++) {
        await tap(tester, find.text('Добавить круг'));
      }
      expect(find.text('Добавить круг'), findsNothing);
      expect(map(tester).selected, 4);
      // Новые не ложатся друг на друга.
      expect({for (final c in map(tester).zone.circles) c.center}.length, 5);

      final controller = map(tester).controller!;
      final corner = tester.getTopLeft(find.byType(AppZoneMap));
      await tester.tapAt(
        corner +
            controller.camera.latLngToScreenOffset(circle(tester, 0).center),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(map(tester).selected, 0);
      await tap(tester, find.text('Убрать круг'));
      expect(map(tester).zone.circles, hasLength(4));
      await tap(tester, find.text('Убрать всю зону'));
      expect(find.text('Сейчас вы едете куда угодно'), findsOneWidget);
      await tap(tester, find.text('Сохранить'));
      expect(server.zones['zones'], isEmpty);
      expect(session.ownMaster!.zone.isEmpty, isTrue);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('нет связи: загрузка, сохранение, уход', (tester) async {
      oneCircle();
      await start(tester);
      await tap(tester, find.text('Профиль'));
      server.offline = true;
      await tap(tester, find.text('Куда выезжаю'));
      expect(find.text('Нет связи с сервером'), findsOneWidget);
      server.offline = false;
      await tap(tester, find.text('Повторить'));

      // Ничего не меняли: уходим без вопроса, сохранять нечего.
      expect(
        tester
            .widget<AppButton>(find.widgetWithText(AppButton, 'Сохранить'))
            .onPressed,
        isNull,
      );
      await tap(tester, find.byTooltip('Езжу на: Меньше'));
      server.offline = true;
      await tap(tester, find.text('Сохранить'));
      expect(find.text('Нет связи с сервером'), findsOneWidget);
      expect(circle(tester).radius, 4500);
      server.offline = false;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tap(tester, find.byTooltip('Назад'));
      await tap(tester, find.text('Остаться'));
      expect(find.byType(ZoneScreen), findsOneWidget);
      await tap(tester, find.byTooltip('Назад'));
      await tap(tester, find.text('Уйти'));
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(server.zones['zones'], [
        {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
      ]);
    });

    testWidgets('клиент видит, выезжает ли мастер, и может отобрать таких', (
      tester,
    ) async {
      server.masters.first.addAll({
        'zones': [
          {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
        ],
        'nearKm': 3,
      });
      Future<void> live(double km) => places.add(
        Place(
          title: 'Дом $km',
          address: 'Чиланзар',
          point: north(chilanzar, km),
        ),
      );
      await start(tester);
      await tap(tester, find.text('Алишер'));
      expect(find.byType(MasterScreen), findsOneWidget);
      expect(find.textContaining('Выберите место'), findsOneWidget);
      await live(1);
      await tester.pumpAndSettle();
      expect(find.text('Выезжает к месту «Дом 1.0»'), findsOneWidget);
      await live(7);
      await tester.pumpAndSettle();
      expect(find.textContaining('но мастер приедет'), findsOneWidget);
      await live(20);
      await tester.pumpAndSettle();
      expect(find.textContaining('плате за проезд'), findsOneWidget);

      await tap(tester, find.byTooltip('Назад'));
      await tap(tester, find.text('Все'));
      expect(find.byType(MasterCard), findsNWidgets(testMasters.length));
      await tap(tester, find.text('Выезжает ко мне'));
      expect(find.byType(MasterCard), findsNWidgets(testMasters.length - 1));
      expect(find.text('Алишер'), findsNothing);
      await tap(tester, find.byTooltip('Фильтры'));
      expect(
        tester
            .widget<AppSwitchRow>(
              find.widgetWithText(AppSwitchRow, 'Выезжает ко мне'),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('мастер отмечает: только мой район', (tester) async {
      oneCircle();
      await open(tester);
      expect(find.text('Чуть дальше'), findsOneWidget);
      await tap(tester, find.text('Только мой район'));
      expect(map(tester).zone.near, 0);
      expect(find.text('Чуть дальше'), findsNothing);
      expect(find.text('Бледное: чуть дальше'), findsNothing);
      expect(find.textContaining('заявку не отправит'), findsOneWidget);
      // Передумал: пояс на месте. И снова включил.
      await tap(tester, find.text('Только мой район'));
      expect(map(tester).zone.near, 3000);
      await tap(tester, find.text('Только мой район'));
      await tap(tester, find.text('Сохранить'));
      expect((server.zones['onlyZone'], server.zones['nearKm']), (true, 0));
      expect(session.ownMaster!.zone.isStrict, isTrue);
      await tester.pump(const Duration(seconds: 5));
      await tap(tester, find.byTooltip('Назад'));
      expect(find.textContaining('дальше не выезжаю'), findsOneWidget);
      await tap(tester, find.text('Куда выезжаю'));
      expect(
        tester
            .widget<AppSwitchRow>(
              find.widgetWithText(AppSwitchRow, 'Только мой район'),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('клиент заранее видит, что мастер не договаривается', (
      tester,
    ) async {
      server.masters.first.addAll({
        'zones': [
          {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
        ],
        'nearKm': 0,
        'onlyZone': true,
      });
      Future<void> live(double km) => places.add(
        Place(
          title: 'Дом $km',
          address: 'Чиланзар',
          point: north(chilanzar, km),
        ),
      );
      const only = 'Работает только в своём районе';
      const notToYou = 'К вам не выезжает: работает только в своём районе';
      await start(tester);
      expect(find.text(only), findsOneWidget);
      await live(1);
      await tester.pumpAndSettle();
      expect(find.text(only), findsNothing);
      expect(find.text(notToYou), findsNothing);
      await live(20);
      await tester.pumpAndSettle();
      expect(find.text(notToYou), findsOneWidget);

      await tap(tester, find.text('Алишер'));
      expect(find.text(only), findsOneWidget);
      expect(find.textContaining('даже за доплату'), findsOneWidget);
      expect(find.textContaining('нужно договориться'), findsNothing);
    });

    test('зона с сервера: половинки, пределы', () async {
      server.zones = {
        'zones': [
          {'lat': 41.28, 'lng': 69.2, 'radiusKm': 2.5},
        ],
        'nearKm': 1,
      };
      final (:zone, :limits) = await loadZone();
      expect(zone.circles.single.radiusKm, 2.5);
      expect(zone.nearKm, 1);
      expect((limits.circles, limits.minKm, limits.maxKm), (5, 1, 100));
      expect((await saveZone(zone)).zone, zone);
    });
  });
}
