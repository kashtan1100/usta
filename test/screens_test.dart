import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:usta/app.dart';
import 'package:usta/screens/filters/filters_screen.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/location.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/schedule.dart';
import 'package:usta/data/schedule.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/user_role.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/booking/place_map_screen.dart';
import 'package:usta/screens/bookings/bookings_screen.dart';
import 'package:usta/screens/schedule/schedule_screen.dart';
import 'package:usta/screens/account/account_screen.dart';
import 'package:usta/screens/call/call_screen.dart';
import 'package:usta/screens/chat/chat_screen.dart';
import 'package:usta/screens/chat/chat_view.dart';
import 'package:usta/screens/chats/chats_screen.dart';
import 'package:usta/screens/favorites/favorites_screen.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/login/code_screen.dart';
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
import 'package:usta/screens/review/review_screen.dart';
import 'package:usta/screens/reviews/reviews_screen.dart';
import 'package:usta/screens/rating/rating_screen.dart';
import 'package:usta/screens/history/history_screen.dart';
import 'package:usta/screens/dispute/dispute_screen.dart';
import 'package:usta/screens/role/role_screen.dart';
import 'package:usta/screens/search/masters_map.dart';
import 'package:usta/screens/search/search_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/screens/zone/zone_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/master_row.dart';

import 'fake_photos.dart';
import 'fake_server.dart';
import 'staff_states.dart';
import 'support_states.dart';
import 'money_states.dart';
import 'reliability_states.dart';

/// Открывает экраны на разных размерах, в светлой и тёмной теме. Если что-то не поместилось,
/// Flutter сообщает об ошибке, и тест падает.
void main() {
  const screens = {
    'маленький телефон': (Size(320, 568), EdgeInsets.zero),
    'Android': (Size(412, 915), EdgeInsets.only(top: 24, bottom: 24)),
    'iPhone': (Size(393, 852), EdgeInsets.only(top: 59, bottom: 34)),
    'iPhone на боку': (
      Size(852, 393),
      EdgeInsets.only(left: 59, right: 59, bottom: 21),
    ),
    'планшет': (Size(768, 1024), EdgeInsets.only(top: 24, bottom: 20)),
    'ноутбук': (Size(1280, 720), EdgeInsets.zero),
    'большой монитор': (Size(1920, 1080), EdgeInsets.zero),
  };

  void setScreen(WidgetTester tester, (Size, EdgeInsets) screen, double scale) {
    final (size, insets) = screen;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = FakeViewPadding(
      left: insets.left,
      top: insets.top,
      right: insets.right,
      bottom: insets.bottom,
    );
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    // Обе темы без лишних повторов: крупный шрифт проверяем в тёмной.
    tester.platformDispatcher.platformBrightnessTestValue = scale == 1
        ? Brightness.light
        : Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    rootBundle.clear();
  }

  Future<void> openScreen(
    WidgetTester tester,
    Finder finder,
    Type screen,
  ) async {
    // В середину экрана: у верхнего края карточку закрывают часы.
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    expect(find.byType(screen), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  screens.forEach((name, screen) {
    for (final textScale in [1.0, 1.5]) {
      testWidgets('$name, шрифт x$textScale', (tester) async {
        final (size, _) = screen;
        setScreen(tester, screen, textScale);
        // Самый первый запуск: приложение спрашивает «Кто вы?».
        final server = await FakeServer.install(role: null);

        Future<void> open(Finder finder, Type screen) =>
            openScreen(tester, finder, screen);

        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(RoleScreen), findsOneWidget);
        // Назад к выбору языка.
        expect(find.byTooltip('Назад'), findsOneWidget);
        await open(find.text('Я клиент'), RoleScreen);
        await open(find.text('Продолжить'), HomeScreen);

        // Меню слева только на компьютере.
        final menu = tester.getCenter(find.text('Профиль'));
        expect(menu.dx < 100, size.width >= 1000);

        await open(find.text('Алишер'), MasterScreen);
        expect(find.text('Позвать мастера'), findsOneWidget);

        await open(find.text('Ванная под ключ'), WorkScreen);
        expect(find.text('Хочу так же'), findsOneWidget);

        // Заявка с ошибками, потом заполненная: просит войти.
        await open(find.text('Хочу так же'), OrderScreen);
        await open(find.text('Отправить заявку'), OrderScreen);
        expect(find.text('Выберите удобное время'), findsOneWidget);
        await tester.enterText(
          find.byType(TextField).first,
          'Ванная под ключ, 5 м². Трубы старые, нужна замена.',
        );
        await tester.enterText(
          find.byType(TextField).last,
          'Чиланзар, 9-й квартал, дом 12, квартира 45, подъезд 3',
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await open(find.byType(AppPhotoButton), OrderScreen);
          await open(find.byType(AppImageButton).last, OrderScreen);
        }
        await tester.enterText(
          find.byType(TextField).at(1),
          'Абдурахмон Мирзаахмедов',
        );
        await tester.pumpAndSettle();
        await open(find.byKey(ValueKey(FakeServer.day(1))), OrderScreen);
        await open(find.text('9–12'), OrderScreen);
        expect(find.textContaining('Мастер ответит до'), findsOneWidget);
        await open(find.text('Отправить заявку'), PhoneScreen);
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();

        await open(find.text('Алишер'), MasterScreen);
        await open(find.text('Все 126'), ReviewsScreen);
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
        await open(find.text('Сантехник'), SearchScreen);
        await open(find.byTooltip('Фильтры'), FiltersScreen);
        await open(find.text('Есть фото до и после'), FiltersScreen);
        await open(find.textContaining('Показать'), SearchScreen);
        await open(find.textContaining('Работы,'), SearchScreen);
        expect(find.text('Ванная под ключ'), findsOneWidget);

        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
        // Гость, потом вошедший клиент с переписками.
        await open(find.text('Чаты'), ChatsScreen);
        expect(find.text('Войдите, чтобы видеть чаты'), findsOneWidget);
        await open(find.text('Войти'), PhoneScreen);
        await tester.enterText(find.byType(TextField), '901234567');
        await open(find.text('Получить код'), CodeScreen);
        await tester.enterText(find.byType(TextField), FakeServer.code);
        await tester.pumpAndSettle();
        expect(find.text('Чатов пока нет'), findsOneWidget);
        server.addClientChats();
        for (var i = 0; i < 60; i++) {
          server.addMessage(server.chats[1], 'Сообщение $i');
        }
        // Обновится само. Пункт меню с двузначным числом.
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(find.byType(AppCountBadge), findsNWidgets(3));
        await open(find.text('Алишер'), ChatView);
        await tester.enterText(
          find.byType(TextField),
          'Да, подойдёт. Дом 12, квартира 45, код от подъезда 1234, '
          'позвоните, пожалуйста, за полчаса.',
        );
        await tester.pumpAndSettle();
        await open(find.byTooltip('Отправить'), ChatView);
        server.offline = true;
        await tester.enterText(find.byType(TextField), 'Не дойдёт');
        await tester.pumpAndSettle();
        await open(find.byTooltip('Отправить'), ChatView);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.text('Удалить'), findsOneWidget);
        server.offline = false;
        await open(find.text('Повторить'), ChatView);
        await open(find.byTooltip('Позвонить'), CallScreen);
        await open(find.text('Микрофон'), CallScreen);
        await open(find.text('Динамик'), CallScreen);
        // Разговор сворачивается в полосу сверху и возвращается.
        server.changeCall('connecting');
        server.changeCall('talking');
        await tester.pumpAndSettle();
        await open(find.text('Чат'), ChatView);
        expect(find.byType(CallScreen), findsNothing);
        await open(find.text('00:00'), CallScreen);
        await open(find.text('Завершить'), ChatView);
        // Звонят мне, и на экране подсказка подлиннее.
        server.ring();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await open(find.text('Ответить'), CallScreen);
        server.changeCall('ended', status: 'failed');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await open(find.text('Закрыть'), ChatView);
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
        await open(find.text('Главная'), HomeScreen);

        // Новая переписка, потом снова гость.
        await open(find.text('Жасур'), MasterScreen);
        await open(find.text('Написать'), ChatScreen);
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        server.chats.clear();
        server.me = null;
        await session.signOut();
        await tester.pumpAndSettle();
        await session.setRole(UserRole.client);
        await tester.pumpAndSettle();
        await open(find.text('Чаты'), ChatsScreen);
        await open(find.text('Главная'), HomeScreen);

        // Нет связи: на главной и в поиске.
        server.offline = true;
        catalog.reset();
        await catalog.load();
        await tester.pumpAndSettle();
        await open(find.text('Повторить'), HomeScreen);
        await open(find.text('Все'), SearchScreen);
        expect(find.text('Нет связи с сервером'), findsOneWidget);
        server.offline = false;
        await open(find.text('Повторить'), SearchScreen);
        await open(find.byTooltip('Назад'), HomeScreen);

        // Клиент: гость, вход через Telegram, профиль.
        await open(find.text('Профиль'), AccountScreen);
        expect(find.text('Вы ещё не вошли'), findsOneWidget);
        server.methods = {'phone', 'telegram'};
        await open(find.text('Войти'), PhoneScreen);
        expect(find.text('Пока не подключено: Google'), findsOneWidget);
        await open(find.text('Войти через Telegram'), CodeScreen);
        await tester.enterText(find.byType(TextField), '0000');
        await tester.pumpAndSettle();
        await open(find.text('Открыть Telegram'), CodeScreen);
        await tester.enterText(find.byType(TextField), FakeServer.code);
        await tester.pumpAndSettle();
        await open(find.text('Способы входа'), AccountScreen);
        await tester.enterText(find.byType(TextField), 'Абдурахмон Мирзаев');
        await open(find.text('Сохранить'), AccountScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.text('Подключить'), PhoneScreen);
        await open(find.byTooltip('Назад'), AccountScreen);
        await open(find.text('Выйти'), Dialog);
        await open(find.widgetWithText(AppButton, 'Выйти').last, RoleScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        server.me = null;
        await open(find.text('Я мастер'), RoleScreen);
        await open(find.text('Продолжить'), PhoneScreen);
        await open(find.text('Получить код'), PhoneScreen);
        expect(find.textContaining('Введите номер'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '901234567');
        await open(find.text('Получить код'), CodeScreen);
        await tester.enterText(find.byType(TextField), '0000');
        await tester.pump(const Duration(minutes: 1));
        await open(find.text('Отправить код ещё раз'), CodeScreen);
        await tester.enterText(find.byType(TextField), '4817');
        await tester.pumpAndSettle();
        await open(find.text('Другое'), MasterFormScreen);

        await open(find.text('Климат'), MasterFormScreen);
        await open(find.text('4–8'), MasterFormScreen);
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Абдурахмон Мирзаахмедов');
        await tester.enterText(fields.at(1), 'Чиланзар, Юнусабад');
        await tester.enterText(fields.at(2), '1500000');
        await tester.pumpAndSettle();
        await open(find.text('Дальше: добавить работы'), NewWorkScreen);
        await open(find.text('Выложить работу'), NewWorkScreen);
        expect(find.text('Укажите срок'), findsOneWidget);
        for (final target in ['До', 'После', 'Добавить ещё фото']) {
          await open(find.text(target), NewWorkScreen);
          await open(find.byType(AppImageButton).last, NewWorkScreen);
        }
        await tester.enterText(fields.at(0), 'Кондиционер');
        await tester.enterText(fields.at(1), 'Кондиционеры');
        await tester.enterText(fields.at(2), '18000000');
        await tester.enterText(fields.at(3), '9');
        await tester.enterText(fields.at(4), 'Повесил блок');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // Последний шаг анкеты: зона, её можно пропустить.
        await open(find.text('Выложить работу'), ZoneScreen);
        await open(find.text('Пропустить'), ProfileScreen);
        // Сообщение «Работа выложена» исчезает само.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byType(AppSelectField), ProfileScreen);
        await open(find.text('Добавить'), NewWorkScreen);
        await open(find.byTooltip('Назад'), ProfileScreen);
        await open(find.byType(AppImageButton), WorkScreen);
        await open(find.byTooltip('Назад'), ProfileScreen);
        await open(find.text('Сменить роль'), RoleScreen);
        await open(find.text('Продолжить'), ProfileScreen);
        await open(find.text('Способы входа'), ProfileScreen);
        await open(find.text('Выйти'), Dialog);
        await open(find.text('Отмена'), ProfileScreen);
        await open(find.text('Абдурахмон Мирзаахмедов').first, MasterScreen);
      });

      testWidgets('проезд: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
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
        server
          ..failPayment = true
          ..addBooking(
            toMe: true,
            actions: ['accept', 'offer', 'decline'],
            body: {'turn': 'master', 'travel': FakeServer.travelJson()},
          )
          ..addBooking(
            days: 2,
            actions: ['accept', 'offer', 'cancel'],
            body: {
              'turn': 'client',
              'travel': FakeServer.travelJson(offers: [450000, 30000, 400000]),
            },
          );
        Future<void> open(Finder finder, Type screen) =>
            openScreen(tester, finder, screen);
        Finder button(String start) => find.byWidgetPredicate(
          (widget) => widget is AppButton && widget.label.startsWith(start),
        );

        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await open(find.text('Записи').first, BookingsScreen);
        // Прямо из карточки: форма цены.
        await open(button('Назвать цену'), BookingsScreen);
        await open(button('Предложить цену'), BookingsScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.textContaining('Проезд: '), BookingScreen);
        await open(find.byTooltip('Назад'), BookingsScreen);

        await open(find.text('Мои заявки, 1'), BookingsScreen);
        await open(find.textContaining('Проезд: '), BookingScreen);
        await open(button('Своя цена'), BookingScreen);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await open(button('Оплатить'), Dialog);
        await open(button('Оплатить').last, BookingScreen);
        expect(button('Повторить оплату'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      });

      testWidgets('записи: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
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
        const task = {
          'task':
              'Течёт кран на кухне и в ванной, нужно поменять смеситель '
              'и проверить трубы под раковиной',
          'photos': ['before', 'sink'],
        };
        server
          ..addBooking(toMe: true, body: task)
          ..addBooking(toMe: true, status: 'accepted', auto: true, days: 2)
          ..addBooking(toMe: true, status: 'cancelled', days: 40)
          ..addBooking(days: 3, body: task)
          ..addBooking(status: 'accepted', days: 5)
          ..addBooking(status: 'declined', days: 6)
          ..addBooking(status: 'no_show', days: -2)
          // Все случаи после начала окна.
          ..addBooking(
            toMe: true,
            status: 'accepted',
            days: -1,
            actions: ['arrive'],
          )
          ..addBooking(
            toMe: true,
            status: 'no_show',
            days: -2,
            actions: ['dispute'],
          )
          ..addBooking(toMe: true, status: 'closed', days: -4)
          ..addBooking(toMe: true, status: 'expired', days: -5)
          ..addBooking(
            toMe: true,
            status: 'done',
            days: -5,
            body: {
              ...task,
              'arrival': 'late',
              'arrivedAt': FakeServer.day(-5).toIso8601String(),
              'review': {
                'author': 'Нигора',
                'stars': 5,
                'text': 'Всё хорошо, спасибо',
                'tags': ['onTime'],
                'photos': <String>[],
              },
            },
          )
          ..addBooking(
            status: 'accepted',
            days: -1,
            actions: ['finish', 'no-show'],
          )
          ..ratingEvents.addAll([
            for (final (kind, delta) in [
              ('review', 0.04),
              ('no_show', -0.31),
              ('on_time', 0.001),
              ('new_rule', null),
            ])
              {
                'bookingId': 11,
                'kind': kind,
                'about': 'Новое правило с сервера',
                'stars': 5,
                'at': FakeServer.day(-5).toIso8601String(),
                'clientName': kind == 'late' ? '' : 'Абдурахмон',
                'counted': delta != null,
                'disputed': false,
                'winner': null,
                'delta': delta,
              },
          ]);
        Future<void> open(Finder finder, Type screen) =>
            openScreen(tester, finder, screen);

        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await open(find.text('Записи').first, BookingsScreen);
        await open(find.text('Завтра, 9–12'), BookingScreen);
        await open(find.text('Отказать'), BottomSheet);
        await open(find.widgetWithText(AppButton, 'Назад'), BookingScreen);
        await tester.tap(find.text('Принять'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await open(find.text('11:30'), BottomSheet);
        await open(find.text('Принять').last, BookingScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад'), BookingsScreen);

        await open(find.text('Мои заявки'), BookingsScreen);
        await open(find.text('Подтверждена').last, BookingScreen);
        expect(find.text('0482'), findsOneWidget);
        await open(find.text('Отменить запись'), Dialog);
        await open(
          find.widgetWithText(AppButton, 'Отменить запись').last,
          BookingScreen,
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад'), BookingsScreen);
        await open(find.text('Ждёт ответа'), BookingScreen);
        await open(find.byTooltip('Назад'), BookingsScreen);

        // Приход, завершение, неявка и спор глазами мастера.
        await open(find.text('Ко мне'), BookingsScreen);
        await open(
          find.text('Введите код клиента, если вы на месте'),
          BookingScreen,
        );
        await open(find.text('Подтвердить приход'), BookingScreen);
        expect(find.text('Введите 4 цифры'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '1111');
        await open(find.text('Подтвердить приход'), BookingScreen);
        expect(find.textContaining('Осталось 4 попытки'), findsOneWidget);
        await tester.enterText(find.byType(TextField), FakeServer.arrivalCode);
        await open(find.text('Подтвердить приход'), BookingScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.text('Работа закончена'), Dialog);
        await open(
          find.widgetWithText(AppButton, 'Работа закончена').last,
          BookingScreen,
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад'), BookingsScreen);
        await open(find.textContaining('оспорьте до'), BookingScreen);
        await open(find.text('Оспорить неявку'), DisputeScreen);
        await open(find.text('Отправить'), DisputeScreen);
        expect(find.text('Напишите, что произошло'), findsWidgets);
        await tester.enterText(
          find.byType(TextField),
          'Приехал в 10:20, звонил в дверь и по телефону, никто не открыл',
        );
        await open(find.text('Отправить'), BookingScreen);
        expect(find.text('Идёт спор'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад'), BookingsScreen);
        await open(find.text('История'), HistoryScreen);
        await open(find.text('Показать ещё'), HistoryScreen);
        await open(find.text('Законченные'), HistoryScreen);
        await open(find.byTooltip('Назад'), BookingsScreen);

        // Клиент: время прошло, потом отзыв и календарь.
        await open(find.text('Мои заявки'), BookingsScreen);
        await open(find.byKey(ValueKey(FakeServer.day(0))), BookingsScreen);
        await open(find.text('Отметьте, как всё прошло').first, BookingScreen);
        await open(find.text('Мастер не пришёл'), Dialog);
        await open(find.widgetWithText(AppButton, 'Назад'), BookingScreen);
        await open(find.text('Работа закончена'), Dialog);
        await open(
          find.widgetWithText(AppButton, 'Работа закончена').last,
          BookingScreen,
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        // Отзыв открывает только оплата.
        expect(find.text('Оставить отзыв'), findsNothing);
        await open(find.text('Оплатить работу'), BottomSheet);
        await tester.enterText(find.byType(TextField).last, '200000');
        await tester.pumpAndSettle();
        final pay = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(AppButton),
        );
        await open(pay, Dialog);
        await open(
          find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(AppButton),
              )
              .first,
          BookingScreen,
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.text('Оставить отзыв'), ReviewScreen);
        await open(find.text('Отправить отзыв'), ReviewScreen);
        expect(find.text('Поставьте оценку'), findsOneWidget);
        await open(find.bySemanticsLabel('4/5'), ReviewScreen);
        for (final tag in ['В срок', 'Чисто', 'Качество']) {
          await open(find.text(tag), ReviewScreen);
        }
        await open(find.byType(AppPhotoButton), ReviewScreen);
        await open(find.byType(AppImageButton).last, ReviewScreen);
        await open(find.text('Отправить отзыв'), MasterScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад'), BookingScreen);
        await open(find.byTooltip('Назад'), BookingsScreen);

        await open(find.text('Профиль'), ProfileScreen);
        await open(find.text('Мой рейтинг'), RatingScreen);
        await open(find.text('Отзыв клиента, 5'), BookingScreen);
        await open(find.byTooltip('Назад'), RatingScreen);
        await open(find.byTooltip('Назад'), ProfileScreen);
        await open(find.text('Моё расписание'), ScheduleScreen);
        for (final window in ['9–12', '12–15', '15–18', '18–21']) {
          await open(find.text(window).first, ScheduleScreen);
        }
        await open(find.byTooltip('Следующий месяц'), ScheduleScreen);
        await open(find.text('Сохранить'), ScheduleScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      });

      testWidgets('надёжность: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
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
        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await checkReliabilityScreens(tester, server);
      });

      testWidgets('деньги: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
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
        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await checkMoneyScreens(tester, server);
      });

      testWidgets('куда ехать: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
        final server = await FakeServer.install();
        await server.signIn(
          form: const MasterForm(
            trades: {Trade.plumber},
            experience: Experience.from1to3,
            fullName: 'Абдурахмон Мирзаахмедов',
            districts: 'Чиланзар',
            priceFrom: 150000,
            point: LatLng(41.3, 69.25),
          ),
        );
        findLocation = () async =>
            (point: const LatLng(41.35, 69.3), accuracy: 900.0);
        final booking = server.addBooking(
          toMe: true,
          actions: ['accept', 'offer', 'decline'],
          body: {'travel': FakeServer.travelJson()},
        );
        for (final hour in [12, 15, 18]) {
          server.addBooking(
            toMe: true,
            hour: hour,
            status: 'accepted',
            body: {if (hour == 18) 'point': null},
          );
        }
        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await bookings.load();
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .push(
              MaterialPageRoute<void>(
                builder: (_) => BookingScreen(bookings.byId(1)!),
              ),
            );
        await tester.pumpAndSettle();
        Future<void> open(Finder finder, Type screen) =>
            openScreen(tester, finder, screen);
        await open(find.bySemanticsLabel('Открыть карту'), PlaceMapScreen);
        // Карте остаётся не меньше трети экрана.
        expect(
          tester.getSize(find.byType(AppMap)).height,
          greaterThan(screen.$1.height / 3),
        );
        await open(find.text('Определить моё место'), PlaceMapScreen);
        expect(find.textContaining('ошибка до'), findsOneWidget);
        booking.addAll({
          'status': 'accepted',
          'address': 'Чиланзар, 9-й квартал, дом 12, подъезд 3, квартира 45',
          'point': FakeServer.exactPoint,
          'area': null,
        });
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        await open(find.text('Маршрут'), PlaceMapScreen);
        await open(find.byTooltip('Назад'), BookingScreen);
      });

      testWidgets('другое время: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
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
        for (final hour in windowHours) {
          server.taken.add('${dayText(FakeServer.day(2))} $hour');
        }
        server
          ..taken.add('${dayText(FakeServer.day(3))} 9')
          ..wanted['${dayText(FakeServer.day(3))} 12'] = 21
          ..addBooking(toMe: true, body: {'rivals': 2})
          ..addMoving(toMe: true, turn: 'master')
          ..addMoving(toMe: true, options: [(3, 12, true)])
          ..addMoving(options: [(3, 12, true), (4, 9, true), (2, 9, false)]);
        Future<void> open(Finder finder, Type screen) =>
            openScreen(tester, finder, screen);

        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await open(find.text('Записи').first, BookingsScreen);
        await open(find.textContaining('1 клиент ждёт'), MovesScreen);
        await open(find.byTooltip(RegExp('Убрать: ')).first, MovesScreen);
        await open(find.text('Добавить время'), PickTimeScreen);
        await open(find.text('Готово'), PickTimeScreen);
        expect(find.text('Выберите, когда нужен мастер'), findsOneWidget);
        final day = find.byKey(ValueKey(FakeServer.day(3)));
        if (day.evaluate().isEmpty) {
          await open(find.byTooltip('Следующий месяц'), PickTimeScreen);
        }
        await open(day, PickTimeScreen);
        expect(find.text('9–12 · Занято'), findsOneWidget);
        await open(find.text('12–15'), PickTimeScreen);
        await open(find.text('12–21'), PickTimeScreen);
        await open(find.text('14:30'), PickTimeScreen);
        await open(find.text('Готово'), MovesScreen);
        await open(find.text('Предложить'), MovesScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад'), BookingsScreen);

        await open(find.text('Мои заявки, 1'), BookingsScreen);
        await open(find.text('Выбрать время'), BookingScreen);
        await open(find.text('Другое время'), PickTimeScreen);
        await open(find.byTooltip('Назад'), BookingScreen);
        await open(find.textContaining('12–15'), BookingScreen);
        await open(find.text('Согласиться на это время'), BookingScreen);
        expect(find.text('0482'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      });

      testWidgets('запасные времена: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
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
        server
          ..taken.add('${dayText(FakeServer.day(3))} 9')
          ..addBooking(
            toMe: true,
            body: {
              'spares': server.sparesJson([(2, 9), (3, 12), (3, 15)]),
            },
          )
          ..addMoving(
            toMe: true,
            turn: 'master',
            body: {
              'actions': ['decline', 'propose', 'shift'],
              'spares': server.sparesJson([(2, 9), (3, 12)]),
              'travel': FakeServer.travelJson(offers: [70000, 50000]),
            },
          )
          ..addBooking(
            body: {
              'spares': server.sparesJson([(2, 9), (3, 12)]),
            },
          );
        Future<void> open(Finder finder, Type screen) =>
            openScreen(tester, finder, screen);

        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await open(find.text('Записи').first, BookingsScreen);
        await open(find.text('Принять').first, BottomSheet);
        await open(find.textContaining('12–15').last, BottomSheet);
        await open(find.text('Принять').last, BookingsScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.textContaining('1 клиент ждёт'), MovesScreen);
        await open(find.text('Уточнить часы'), BottomSheet);
        await open(find.text('Перенести запись').last, MovesScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад'), BookingsScreen);

        await open(find.textContaining('Мои заявки'), BookingsScreen);
        await open(
          find.textContaining('Мастер ответит до').first,
          BookingScreen,
        );
        await open(find.text('Изменить список'), SpareTimesScreen);
        await open(find.byTooltip(RegExp('Убрать: ')).first, SpareTimesScreen);
        final day = find.byKey(ValueKey(FakeServer.day(3)));
        if (day.evaluate().isEmpty) {
          await open(find.byTooltip('Следующий месяц'), SpareTimesScreen);
        }
        await open(day, SpareTimesScreen);
        await open(find.text('18–21'), SpareTimesScreen);
        await open(find.text('Сохранить'), BookingScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      });

      testWidgets('поддержка: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
        await checkSupportScreens(tester);
      });

      testWidgets('панель: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
        await checkStaffScreens(tester);
      });

      testWidgets('фото: $name, шрифт x$textScale', (tester) async {
        setScreen(tester, screen, textScale);
        final server = await FakeServer.install();
        await server.signIn();
        await checkPhotoScreens(tester, server);
      });

      testWidgets('избранное и места: $name, шрифт x$textScale', (
        tester,
      ) async {
        setScreen(tester, screen, textScale);
        final server = await FakeServer.install();
        findLocation = () async =>
            throw const LocationException(LocationProblem.blocked);
        Future<void> open(Finder finder, Type screen) =>
            openScreen(tester, finder, screen);

        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await open(find.text('Избранное'), FavoritesScreen);
        expect(find.text('Войдите, чтобы сохранять мастеров'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await server.signIn(
          form: const MasterForm(
            trades: {Trade.plumber},
            experience: Experience.from1to3,
            fullName: 'Абдурахмон Мирзаахмедов',
            districts: 'Чиланзар',
            priceFrom: 150000,
            point: LatLng(41.3, 69.25),
          ),
        );
        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        await open(find.text('Избранное'), FavoritesScreen);
        await open(find.text('Найти мастера'), HomeScreen);
        await open(find.byTooltip('В избранное').first, HomeScreen);
        await open(find.text('Избранное'), FavoritesScreen);
        await open(find.text('Главная'), HomeScreen);

        // Первое место: карта, отказ геолокации, адрес.
        await open(find.text('Выбрать место'), PointScreen);
        await open(find.text('Определить моё место'), PointScreen);
        expect(find.textContaining('закрыт'), findsOneWidget);
        await open(find.text('Город'), PointScreen);
        await open(find.text('Фергана'), PointScreen);
        await tester.tapAt(tester.getCenter(find.byType(AppMap)));
        // Карта ждёт, не второе ли это нажатие.
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await open(find.text('Выбрать эту точку'), PlaceScreen);
        await open(find.text('Другое'), PlaceScreen);
        final fields = find.byType(TextField);
        const address = 'Чиланзар, 9-й квартал, улица Катартал, дом 12';
        await tester.enterText(fields.at(0), address);
        await tester.enterText(fields.at(1), 'подъезд 3, этаж 4, квартира 45');
        await tester.enterText(fields.at(2), 'У бабушки на старой квартире');
        await tester.pumpAndSettle();
        await open(find.text('Сохранить'), HomeScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.text('У бабушки на старой квартире'), PlacesScreen);
        await open(find.byTooltip(RegExp('Изменить: ')), PlaceScreen);
        await open(find.text('Удалить место'), Dialog);
        await open(find.text('Отмена'), PlaceScreen);
        await open(find.byTooltip('Назад'), PlacesScreen);
        await open(find.byTooltip('Назад'), HomeScreen);

        // Мастера на карте.
        await open(find.text('Все'), SearchScreen);
        await open(find.text('На карте'), MastersMap);
        await tester.tap(find.bySemanticsLabel('Дильшод').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await open(find.byType(MasterRow), MasterScreen);
        await open(find.text('Позвать мастера'), OrderScreen);
        await open(find.text('Выбрать другое место'), PlacesScreen);
        await open(find.byTooltip('Назад'), OrderScreen);
        await open(find.byTooltip('Назад'), MasterScreen);
        await open(find.byTooltip('Назад'), SearchScreen);
        await open(find.byTooltip('Назад'), HomeScreen);

        // Зона мастера глазами клиента, у выбранного места.
        server.masters.first.addAll({
          'zones': [
            {'lat': 41.28, 'lng': 69.2, 'radiusKm': 5},
            {'lat': 41.36, 'lng': 69.35, 'radiusKm': 2.5},
          ],
          'nearKm': 3,
        });
        await catalog.load();
        await tester.pumpAndSettle();
        await open(find.text('Алишер'), MasterScreen);
        expect(find.text('Куда выезжает'), findsOneWidget);
        await open(find.text('Выбрать другое место'), PlacesScreen);
        await open(find.byTooltip('Назад'), MasterScreen);
        await open(find.byTooltip('Назад'), HomeScreen);

        // Точка мастера в кабинете.
        await open(find.text('Профиль'), ProfileScreen);
        await open(find.text('Изменить точку'), PointScreen);
        await open(find.byTooltip('Назад'), ProfileScreen);

        // Куда выезжаю: круги, пояс, уход без сохранения.
        await open(find.text('Куда выезжаю'), ZoneScreen);
        expect(find.text('Сейчас вы едете куда угодно'), findsOneWidget);
        await open(find.text('Отметить зону'), ZoneScreen);
        for (var i = 0; i < 4; i++) {
          await open(find.text('Добавить круг'), ZoneScreen);
        }
        expect(find.textContaining('не больше 5'), findsOneWidget);
        await open(find.byTooltip('Езжу на: Больше'), ZoneScreen);
        await open(find.byTooltip('Чуть дальше: Больше'), ZoneScreen);
        await open(find.text('Изменить место'), PointScreen);
        await open(find.byTooltip('Назад'), ZoneScreen);
        await open(find.byTooltip('Назад').last, Dialog);
        await open(find.text('Остаться'), ZoneScreen);
        await open(find.text('Сохранить'), ZoneScreen);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await open(find.byTooltip('Назад').last, ProfileScreen);
        expect(find.textContaining('5 кругов, чуть дальше'), findsOneWidget);
      });
    }
  });
}
