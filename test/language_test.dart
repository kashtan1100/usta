import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/calls.dart';
import 'package:usta/data/language.dart';
import 'package:usta/data/schedule.dart';
import 'package:usta/data/session.dart';
import 'package:usta/l10n/booking_labels.dart';
import 'package:usta/l10n/travel_labels.dart';
import 'package:usta/l10n/trip_labels.dart';
import 'package:usta/l10n/formats.dart';
import 'package:usta/l10n/translations.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/chat.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/schedule.dart';
import 'package:usta/models/search.dart';
import 'package:usta/models/staff/staff_role.dart';
import 'package:usta/models/text_search.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/account/account_screen.dart';
import 'package:usta/screens/blocked/blocked_screen.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/booking/place_map_screen.dart';
import 'package:usta/screens/call/call_screen.dart';
import 'package:usta/screens/chat/chat_screen.dart';
import 'package:usta/screens/collection/collection_screen.dart';
import 'package:usta/screens/dispute/dispute_screen.dart';
import 'package:usta/screens/filters/filters_screen.dart';
import 'package:usta/screens/history/history_screen.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/language/language_screen.dart';
import 'package:usta/screens/login/phone_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/master_form/master_form_screen.dart';
import 'package:usta/screens/new_work/new_work_screen.dart';
import 'package:usta/screens/move/moves_screen.dart';
import 'package:usta/screens/move/pick_time_screen.dart';
import 'package:usta/screens/move/spare_times_screen.dart';
import 'package:usta/screens/order/order_screen.dart';
import 'package:usta/screens/place/place_screen.dart';
import 'package:usta/screens/place/places_screen.dart';
import 'package:usta/screens/place/point_screen.dart';
import 'package:usta/screens/profile/profile_screen.dart';
import 'package:usta/screens/rating/rating_screen.dart';
import 'package:usta/screens/review/review_screen.dart';
import 'package:usta/screens/reviews/reviews_screen.dart';
import 'package:usta/screens/role/role_screen.dart';
import 'package:usta/screens/schedule/schedule_screen.dart';
import 'package:usta/screens/search/search_screen.dart';
import 'package:usta/screens/support/new_ticket_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/screens/zone/zone_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import '../tool/uz_cyrillic.dart';
import 'fake_photos.dart';
import 'fake_server.dart';
import 'money_states.dart';
import 'reliability_states.dart';
import 'staff_states.dart';
import 'support_states.dart';

const files = {
  AppLanguage.russian: 'ru',
  AppLanguage.uzbek: 'uz',
  AppLanguage.uzbekCyrillic: 'uz_Cyrl',
  AppLanguage.english: 'en',
};

String read(AppLanguage language) =>
    File('design/locales/${files[language]}.json').readAsStringSync();

Map<String, String> texts(AppLanguage language) {
  final result = <String, String>{};
  void add(Map<String, dynamic> json, String prefix) => json.forEach(
    (key, value) => value is String
        ? result['$prefix$key'] = value
        : add(value as Map<String, dynamic>, '$prefix$key.'),
  );
  add(jsonDecode(read(language)) as Map<String, dynamic>, '');
  return result;
}

void main() {
  final russian = texts(AppLanguage.russian);

  /// Что подставляют в текст: переменные и ссылки.
  Set<String> slots(String text) => {
    // Формы числа это слова в скобках, а не переменные.
    for (final match in RegExp(
      r'(?<!(?:one|few|many|other) )\{(\w+)[,}]|(</?link>)',
    ).allMatches(text))
      match[1] ?? match[2]!,
  };

  for (final language in AppLanguage.values) {
    test('перевод полный: ${language.title}', () {
      final own = texts(language);
      expect(own.keys.toSet(), russian.keys.toSet());
      own.forEach((key, text) {
        expect(text.trim(), isNotEmpty, reason: key);
        expect(slots(text), slots(russian[key]!), reason: key);
        // В формах числа апостроф ' служебный, нужен ’.
        expect(text, isNot(contains("'")), reason: key);
      });
    });
  }

  test('узбекская латиница новая, без старых букв', () {
    texts(AppLanguage.uzbek).forEach((key, text) {
      final own = text.replaceAll(RegExp('Google|Telegram'), '');
      expect(
        own,
        isNot(matches(RegExp('sh|ch|[oOgG][ʻʼ‘’]|[wñİıа-яё]'))),
        reason: key,
      );
    });
  });

  test('кириллица собрана из латиницы: dart run tool/uz_cyrillic.dart', () {
    String plain(String text) => text.replaceAll('\r\n', '\n');
    expect(
      plain(read(AppLanguage.uzbekCyrillic)),
      cyrillicFile(read(AppLanguage.uzbek)),
    );
  });

  testWidgets('числа, даты и сроки на каждом языке', (tester) async {
    String plain(String text) => text.replaceAll(RegExp('[\u00A0\u202F]'), ' ');
    final now = DateTime(2026, 3, 4);
    Future<List<String>> show(AppLanguage language) async {
      rootBundle.clear();
      final t = (await tester.runAsync(
        () => Translations.delegate.load(language.locale),
      ))!;
      return [
        t('common.works', {'count': 21}),
        t.word('common.years', 9),
        t.amount(4200000),
        t.shortAmount(500000),
        t.rating(4.9),
        t.date(DateTime(2026, 3, 5), now: now),
        t.date(DateTime(2025, 12, 5), now: now),
        t.fullDay(DateTime(2026, 3, 3)),
        t.month(now),
        t.weekdayShort(2),
        t.shortDate(DateTime(2025, 12, 5), now: now),
        t.time(DateTime(2026, 3, 4, 14, 5)),
      ].map(plain).toList();
    }

    // Даты загружает сам Flutter, когда открывается приложение.
    await FakeServer.install();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();

    expect(await show(AppLanguage.uzbek), [
      '21 ta iş', 'yil', '4,2 mln', '500 ming', '4,9', //
      '5-mart', '2025-yil 5-dekabr', 'Seşanba, 3-mart', 'Mart 2026', 'se',
      '05.12.2025', '14:05',
    ]);
    expect(await show(AppLanguage.uzbekCyrillic), [
      '21 та иш', 'йил', '4,2 млн', '500 минг', '4,9', //
      '5-март', '2025-йил 5-декабрь', 'Сешанба, 3-март', 'Март 2026', 'се',
      '05.12.2025', '14:05',
    ]);
    expect(await show(AppLanguage.english), [
      '21 projects', 'years', '4.2M', '500K', '4.9', //
      'March 5', 'December 5, 2025', 'Tuesday, March 3', 'March 2026', 'Tue',
      '12/5/2025', '14:05',
    ]);
  });

  test('поиск понимает и новые, и старые узбекские буквы', () {
    expect(matchesWords('eshik', ['Eşik']), isTrue);
    expect(matchesWords("bo'yoq", ['Böyoq']), isTrue);
    expect(matchesWords('şkaf', ['Shkaf']), isTrue);
  });

  group('в приложении', () {
    setUp(() {
      rootBundle.clear();
      addTearDown(() async {
        await language.choose(AppLanguage.russian);
        await language.confirm();
      });
    });

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    void phone(WidgetTester tester, [Size size = const Size(390, 844)]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }

    testWidgets('первый вход: язык, роль, назад и другой язык', (tester) async {
      phone(tester);
      tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
      await FakeServer.install(role: null);
      await language.restore(isNew: true);
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();

      // Предложен язык телефона.
      expect(find.byType(LanguageScreen), findsOneWidget);
      expect(find.text('Choose your language'), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);

      // Меняется сразу, но дальше сам не уходит.
      await tap(tester, find.text('Ўзбекча'));
      expect(find.text('Тилни танланг'), findsOneWidget);
      await tap(tester, find.text('Давом этиш'));
      expect(find.text('Сиз кимсиз?'), findsOneWidget);

      // Ошиблись: назад кнопкой на экране.
      await tap(tester, find.byTooltip('Орқага'));
      expect(find.byType(LanguageScreen), findsOneWidget);
      await tap(tester, find.text('Özbekça'));
      await tap(tester, find.text('Davom etiş'));
      expect(find.text('Siz kimsiz?'), findsOneWidget);

      // И кнопкой «Назад» телефона.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LanguageScreen), findsOneWidget);
      await tap(tester, find.text('Davom etiş'));
      await tap(tester, find.text('Men mijozman'));
      await tap(tester, find.text('Davom etiş'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Yaqin atrofdagi ustalar'), findsOneWidget);

      // Следующий запуск уже не спрашивает.
      final storage = await SharedPreferences.getInstance();
      expect(storage.getString('language'), 'uzbek');
      await language.restore(isNew: true);
      expect(language.asking, isFalse);
      expect(language.current, AppLanguage.uzbek);

      // Сменить можно в профиле.
      await tap(tester, find.text('Profil'));
      await tap(tester, find.text('English'));
      expect(find.text('My profile'), findsOneWidget);
      expect(storage.getString('language'), 'english');
    });

    testWidgets('кто уже пользуется, того не спрашивают', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await FakeServer.install();
      await language.restore(isNew: false);
      expect(language.asking, isFalse);
      expect(language.current, AppLanguage.russian);
    });

    for (final own in AppLanguage.values) {
      for (final (size, scale) in [
        (const Size(320, 568), 1.5),
        (const Size(393, 852), 1.0),
        (const Size(768, 1024), 1.0),
        (const Size(1280, 720), 1.0),
      ]) {
        testWidgets('деньги: ${own.title}, ${size.width}', (tester) async {
          phone(tester, size);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          final server = await FakeServer.install();
          await server.signIn(
            form: const MasterForm(
              trades: {Trade.plumber},
              experience: Experience.from1to3,
              fullName: 'Абдурахмон Мирзаахмедов',
              districts: 'Чиланзар',
              priceFrom: 150000,
              hourPrice: 80000,
            ),
          );
          await language.choose(own);
          await tester.pumpWidget(const UstaApp());
          await tester.pumpAndSettle();
          await checkMoneyScreens(tester, server);
        });

        testWidgets('надёжность: ${own.title}, ${size.width}', (tester) async {
          phone(tester, size);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          final server = await FakeServer.install();
          await server.signIn(
            form: const MasterForm(
              trades: {Trade.plumber},
              experience: Experience.from1to3,
              fullName: 'Абдурахмон Мирзаахмедов',
              districts: 'Чиланзар',
              priceFrom: 150000,
            ),
          );
          await language.choose(own);
          await tester.pumpWidget(const UstaApp());
          await tester.pumpAndSettle();
          await checkReliabilityScreens(tester, server);
        });

        testWidgets('фото: ${own.title}, ${size.width}', (tester) async {
          phone(tester, size);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          final server = await FakeServer.install();
          await server.signIn();
          await language.choose(own);
          await checkPhotoScreens(tester, server);
        });

        testWidgets('всё помещается: ${own.title}, ${size.width}', (
          tester,
        ) async {
          phone(tester, size);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          final server = await FakeServer.install();
          await server.signIn(
            staff: StaffRole.admin,
            form: const MasterForm(
              trades: {Trade.plumber},
              experience: Experience.from1to3,
              fullName: 'Абдурахмон Мирзаахмедов',
              districts: 'Чиланзар',
              priceFrom: 150000,
            ),
          );
          for (final toMe in [true, false]) {
            server
              ..addBooking(toMe: toMe)
              ..addBooking(toMe: toMe, status: 'accepted', auto: true, days: 2)
              ..addBooking(
                toMe: toMe,
                status: 'accepted',
                days: -1,
                actions: toMe ? ['arrive', 'finish'] : ['finish', 'no-show'],
              )
              ..addBooking(
                toMe: toMe,
                status: 'no_show',
                days: -2,
                actions: [if (toMe) 'dispute'],
              )
              ..addBooking(toMe: toMe, status: 'done', days: -3)
              ..addBooking(toMe: toMe, status: 'closed', days: -4)
              ..addBooking(toMe: toMe, status: 'expired', days: -5)
              // Другое время: ждём мастера, ждём клиента, своё время,
              // мастер закрыл день и промолчал, время так и не нашли.
              ..addBooking(
                toMe: toMe,
                body: {
                  if (toMe) 'rivals': 3,
                  if (toMe)
                    'silence': {
                      'result': 'moving',
                      'cost': 0,
                      'level': 'ok',
                      'pauseDays': null,
                    },
                },
              )
              ..addMoving(toMe: toMe, turn: 'master')
              ..addMoving(
                toMe: toMe,
                options: [(1, 12, true), (2, 15, true), (3, 9, false)],
              )
              ..addMoving(toMe: toMe, options: [(1, 12, false)])
              ..addMoving(toMe: toMe, reason: 'schedule', silent: true)
              ..addBooking(
                toMe: toMe,
                status: 'expired',
                days: -6,
                body: {
                  'move': {'reason': 'taken', 'silent': false},
                },
              )
              // Работа на два окна, с часом приезда.
              ..addBooking(
                toMe: toMe,
                status: 'accepted',
                days: 8,
                body: {
                  'endsAt': windowStart(
                    FakeServer.day(8),
                    15,
                  ).toIso8601String(),
                  'arriveAt': windowStart(
                    FakeServer.day(8),
                    10,
                  ).toIso8601String(),
                },
              );
            for (final hour in windowHours) {
              server.taken.add('${dayText(FakeServer.day(1))} $hour');
            }
            // Договор о проезде: с начала, чужая цена, своя цена.
            for (final (offers, actions) in [
              (<int>[], ['accept', 'offer', 'decline', 'cancel']),
              ([50000], ['accept', 'offer', 'decline', 'cancel']),
              ([50000, 300000], ['accept', 'offer', 'decline', 'cancel']),
              ([50000, 300000], ['decline', 'cancel']),
            ]) {
              server.addBooking(
                toMe: toMe,
                days: 3,
                actions: [
                  for (final action in actions)
                    if (action != (toMe ? 'cancel' : 'decline')) action,
                ],
                body: {'travel': FakeServer.travelJson(offers: offers)},
              );
            }
            for (final (payment, status) in [
              ('charging', 'pending'),
              ('charging', 'expired'),
              ('failed', 'pending'),
              ('failed', 'expired'),
              ('paid', 'accepted'),
              ('paid', 'no_show'),
              ('disputed', 'no_show'),
              ('released', 'done'),
              ('refunding', 'closed'),
              ('refunded', 'cancelled'),
            ]) {
              final soon = DateTime.now().add(const Duration(hours: 5));
              server.addBooking(
                toMe: toMe,
                days: 4,
                status: status,
                actions: [
                  if (payment == 'failed' && !toMe) ...['pay', 'cancel'],
                ],
                body: {
                  'travel': FakeServer.travelJson(
                    level: payment == 'failed' ? 'unknown' : 'outside',
                    offers: [50000],
                    agreed: true,
                    payment: payment,
                    refundUntil: status == 'accepted' ? soon : null,
                    refundAt: status == 'no_show' ? soon : null,
                  ),
                },
              );
            }
          }
          server.travel = {
            'level': 'outside',
            'negotiable': true,
            'distanceKm': 120,
            'beyondKm': 105,
            'suggestedPrice': 500000,
            'canPay': true,
          };
          // Запасные времена: что видят оба и во что они превращаются.
          for (final toMe in [true, false]) {
            final spares = {
              'spares': server.sparesJson([(2, 9), (3, 15)]),
            };
            final old = FakeServer.day(1).toIso8601String();
            server
              ..addBooking(toMe: toMe, body: spares)
              ..addMoving(
                toMe: toMe,
                turn: 'master',
                body: {
                  ...spares,
                  if (toMe) 'actions': ['decline', 'propose', 'shift'],
                },
              )
              ..addBooking(
                toMe: toMe,
                status: 'accepted',
                actions: [toMe ? 'shift' : 'cancel'],
                body: {...spares, 'wantedAt': old},
              )
              ..addBooking(
                toMe: toMe,
                status: 'accepted',
                body: {'movedFrom': old},
              )
              ..addBooking(
                toMe: toMe,
                status: 'cancelled',
                body: {'movedFrom': old},
              );
          }
          addTickets(server);
          server
            ..addClientChats()
            // Кнопки и ползунки зоны, она же на странице мастера.
            ..zones = {
              'zones': [
                {'lat': 41.28, 'lng': 69.2, 'radiusKm': 12.5},
                {'lat': 41.36, 'lng': 69.35, 'radiusKm': 2.5},
              ],
              'nearKm': 3,
            };
          server.masters.first.addAll(server.zones);
          for (final (kind, delta) in [
            ('review', 0.04),
            ('no_show', -0.31),
            ('late', -0.1),
            ('no_answer', 0.001),
            ('dispute_lost', null),
          ]) {
            server.ratingEvents.add({
              'bookingId': 5,
              'kind': kind,
              'about': 'Кран',
              'stars': 5,
              'at': FakeServer.day(-5).toIso8601String(),
              'clientName': 'Нигора',
              'counted': delta != null,
              'disputed': false,
              'winner': null,
              'delta': delta,
            });
          }
          await language.choose(own);
          await tester.pumpWidget(const UstaApp());
          await tester.pumpAndSettle();
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          final t = Translations.of(tester.element(find.byType(HomeScreen)));

          // Разделы меню.
          for (final key in ['favorites', 'bookings', 'chats', 'home']) {
            await tester.tap(find.text(t('nav.$key')).last);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: key);
          }
          await bookings.load();

          final master = catalog.masters!.first;
          final work = master.works.first;
          final items = [
            for (var id = 1; id <= server.bookings.length; id++)
              await bookings.find(id),
          ];
          // Подписи всех случаев находятся.
          for (final booking in items) {
            t
              ..bookingStatus(booking)
              ..bookingNote(booking)
              ..bookingHints(booking)
              ..travelNote(booking)
              ..tripNote(booking);
          }
          // Звонок со всеми подписями: он стоит поверх остальных экранов.
          for (final refusal in [null, 'offline', 'busy', 'failed']) {
            server.callRefusal = refusal;
            await calls.start(ChatPeer.master(master));
            await tester.pumpAndSettle();
            expect(find.byType(CallScreen), findsOneWidget);
            expect(tester.takeException(), isNull, reason: 'звонок $refusal');
            calls
              ..end()
              ..dismiss();
            await tester.pumpAndSettle();
          }
          server.ring();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'входящий');
          calls.end();
          await tester.pumpAndSettle();
          for (final screen in <Widget>[
            const LanguageScreen(),
            const RoleScreen(),
            const PhoneScreen(),
            const AccountScreen(),
            const MasterFormScreen(),
            const ProfileScreen(),
            const NewWorkScreen(),
            const ScheduleScreen(),
            const ZoneScreen(isOffer: true),
            const RatingScreen(),
            const HistoryScreen(toMe: true),
            const PlacesScreen(),
            const PlaceScreen(),
            const PointScreen(),
            const SearchScreen(),
            FiltersScreen(initial: const SearchFilters(), count: (_) => 12),
            MasterScreen(master: master),
            CollectionScreen(
              master: master,
              collection: master.collections.first,
            ),
            WorkScreen(master: master, work: work),
            OrderScreen(master: master, work: work),
            ReviewsScreen(master: master),
            ReviewScreen(master: master, booking: items.last),
            ChatScreen(ChatPeer.master(master)),
            DisputeScreen(items[3]),
            ...await supportScreens(items.first),
            ...await staffScreens(server),
            for (final booking in items) BookingScreen(booking),
            for (final booking in items)
              if (booking.toMe && booking.place != null)
                PlaceMapScreen(booking),
            const MovesScreen(),
            for (final booking in items)
              if (booking.isMoving) PickTimeScreen(booking),
            for (final booking in items)
              if (booking.can(BookingAction.spare) && booking.spares.isNotEmpty)
                SpareTimesScreen.booking(booking),
          ]) {
            navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$screen');
            // Ошибки в полях: их текст тоже должен поместиться.
            final button = find.descendant(
              of: find.byType(AppBottomBar),
              matching: find.byType(AppButton),
            );
            if (screen is OrderScreen ||
                screen is PickTimeScreen ||
                screen is NewWorkScreen ||
                screen is NewTicketScreen ||
                screen is ReviewScreen) {
              if (button.evaluate().isNotEmpty) {
                await tester.tap(button.last);
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull, reason: '$screen');
              }
            }
            navigator.popUntil((route) => route.isFirst);
            await tester.pumpAndSettle();
          }

          // Доступ закрыли, потом вернули.
          for (final until in [null, FakeServer.day(400)]) {
            server.me!['blocked'] = {
              'until': until?.toIso8601String(),
              'reason': 'Грубость в переписке с клиентами',
            };
            await session.refresh();
            await tester.pumpAndSettle();
            expect(find.byType(BlockedScreen), findsOneWidget);
            expect(tester.takeException(), isNull, reason: 'закрыт');
          }
          server.me!['blocked'] = null;
          await session.refresh();
          await tester.pumpAndSettle();

          // «Только мой район»: у мастера, в каталоге и в заявке.
          server
            ..zones = {...server.zones, 'nearKm': 0, 'onlyZone': true}
            ..travel = {...server.travel, 'onlyZone': true};
          server.masters.first.addAll(server.zones);
          await catalog.load();
          final strict = catalog.masters!.first;
          for (final screen in [
            const SearchScreen(),
            const ZoneScreen(),
            MasterScreen(master: strict),
            OrderScreen(master: strict),
          ]) {
            navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'район: $screen');
            navigator.popUntil((route) => route.isFirst);
            await tester.pumpAndSettle();
          }
        });
      }
    }
  });
}
