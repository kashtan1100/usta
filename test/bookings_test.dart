import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/schedule.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/schedule.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/user_role.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/widgets/booking_card.dart';
import 'package:usta/screens/home/home_menu.dart';
import 'package:usta/screens/schedule/day_hours.dart';
import 'package:usta/screens/schedule/schedule_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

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

  Future<void> start(WidgetTester tester, {double width = 390}) async {
    tester.view.physicalSize = Size(width, 1400);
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

  /// Список обновляется сам раз в пять секунд.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  test('время по Ташкенту, где бы ни был телефон', () {
    // 23:30 четверга в Ташкенте это ещё 18:30 по Гринвичу.
    final late = DateTime.utc(2026, 12, 31, 18, 30);
    expect(dayOf(late), DateTime.utc(2026, 12, 31));
    expect(dayOf(late.add(const Duration(minutes: 30))), DateTime.utc(2027));
    expect(windowStart(DateTime.utc(2027), 9), DateTime.utc(2027, 1, 1, 4));

    final slots = FreeSlots(
      from: DateTime.utc(2027),
      to: DateTime.utc(2027, 1, 2),
      answerBy: DateTime.utc(2027, 1, 1, 5),
      days: const {},
    );
    // Не позже начала окна.
    expect(slots.answerBy(DateTime.utc(2027), 9), DateTime.utc(2027, 1, 1, 4));
    expect(slots.answerBy(DateTime.utc(2027), 12), DateTime.utc(2027, 1, 1, 5));
    expect(slots.isFree(null, null), isFalse);
  });

  testWidgets('меню из пяти пунктов целиком видно на 320', (tester) async {
    await start(tester, width: 320);
    for (final label in ['Главная', 'Избранное', 'Записи', 'Чаты', 'Профиль']) {
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(HomeMenu), matching: find.text(label)),
      );
      expect(text.didExceedMaxLines, isFalse, reason: label);
      expect(
        text.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(text.size.width),
        reason: label,
      );
    }
  });

  testWidgets('гость входит прямо из записей', (tester) async {
    await start(tester);
    await openTab(tester);
    await tap(tester, find.text('Войти'));
    await tester.enterText(find.byType(TextField), '901234567');
    await tap(tester, find.text('Получить код'));
    await tester.enterText(find.byType(TextField), FakeServer.code);
    await tester.pumpAndSettle();
    expect(find.text('Записей пока нет'), findsOneWidget);
    await tap(tester, find.text('Найти мастера'));
    expect(find.text('Мастера рядом'), findsOneWidget);
  });

  testWidgets('клиент: статусы, код, обновление и отмена', (tester) async {
    await server.signIn();
    final first = server.addBooking();
    server
      ..addBooking(status: 'declined', days: 2)
      ..addBooking(status: 'accepted', auto: true, days: 3, master: 0);
    await start(tester);
    await openTab(tester);
    expect(find.text('Завтра, 9–12'), findsOneWidget);
    expect(find.text('Ждёт ответа'), findsOneWidget);
    expect(find.textContaining('Мастер ответит до'), findsOneWidget);
    expect(find.text('Мастер отказал'), findsOneWidget);
    expect(
      find.text('Мастер не ответил вовремя, запись подтвердилась сама'),
      findsOneWidget,
    );
    expect(find.text('Ко мне'), findsNothing);
    expect(find.text('Принять'), findsNothing);

    // Мастер ответил, список узнал об этом сам.
    first
      ..['status'] = 'accepted'
      ..['arrivalCode'] = '0482';
    await wait(tester);
    expect(find.text('Ждёт ответа'), findsNothing);
    expect(find.text('Подтверждена'), findsNWidgets(2));

    await tap(tester, find.text('Завтра, 9–12'));
    expect(find.byType(BookingScreen), findsOneWidget);
    expect(find.text('0482'), findsOneWidget);
    await tap(tester, find.text('Отменить запись'));
    await tap(tester, find.widgetWithText(AppButton, 'Назад'));
    expect(first['status'], 'accepted');
    await tap(tester, find.text('Отменить запись'));
    await tap(tester, find.widgetWithText(AppButton, 'Отменить запись').last);
    expect(first['status'], 'cancelled');
    expect(find.text('Вы отменили'), findsOneWidget);
    expect(find.text('0482'), findsNothing);
    expect(find.text('Отменить запись'), findsNothing);
    await wait(tester);
  });

  testWidgets('мастер: принять, отказать, опоздать с ответом', (tester) async {
    await server.signIn(form: form);
    server
      ..addBooking(toMe: true)
      ..addBooking(toMe: true, hour: 12)
      ..addBooking(toMe: true, hour: 15)
      // Его собственная заявка другому мастеру.
      ..addBooking(days: 4);
    await start(tester);
    // Число на «Записях» видно с главной.
    expect(
      find.descendant(of: find.byType(HomeMenu), matching: find.text('3')),
      findsOneWidget,
    );
    await openTab(tester);
    expect(find.text('Новые заявки'), findsOneWidget);
    expect(find.text('Ко мне, 3'), findsOneWidget);
    expect(find.byType(BookingCard), findsNWidgets(3));
    expect(find.textContaining('осталось 42 минуты'), findsNWidgets(3));

    await tap(tester, find.text('Принять').first);
    // Сначала время: на сколько окон и во сколько приедет.
    expect(server.bookings[0]['status'], 'pending');
    await tap(tester, find.text('9–15'));
    await tap(tester, find.text('10:30'));
    await tap(tester, find.text('Принять').last);
    expect(server.bodies.last, {
      'hours': [9, 12],
      'arriveAt': '10:30',
    });
    expect(server.bookings[0]['status'], 'accepted');
    expect(find.text('Предстоящие'), findsOneWidget);
    await wait(tester);

    await tap(tester, find.text('Отказать').first);
    await tap(tester, find.widgetWithText(AppButton, 'Отказать').last);
    expect(server.bookings[1]['status'], 'declined');
    await wait(tester);

    // Срок вышел, пока мастер думал.
    server.failWith = 'answerExpired';
    server.bookings[2]
      ..['status'] = 'accepted'
      ..['autoAccepted'] = true;
    await tap(tester, find.text('Принять'));
    await tap(tester, find.text('Принять').last);
    expect(
      find.text('Время на ответ вышло, заявка закрепилась за вами'),
      findsOneWidget,
    );
    expect(find.text('Принять'), findsNothing);
    expect(
      find.text('Вы не ответили вовремя, заявка закрепилась за вами'),
      findsOneWidget,
    );
    await wait(tester);

    // Кода клиента мастер не видит, отменить не может.
    await tap(tester, find.text('Завтра, 9–15'));
    expect(find.text('Код для мастера'), findsNothing);
    expect(find.text('Отменить запись'), findsNothing);
    await tap(tester, find.byTooltip('Назад'));

    await tap(tester, find.text('Мои заявки'));
    expect(find.byType(BookingCard), findsOneWidget);
    expect(find.text('Жасур'), findsOneWidget);
  });

  testWidgets('мастер: код прихода и конец работы', (tester) async {
    await server.signIn(form: form);
    final booking = server.addBooking(
      toMe: true,
      status: 'accepted',
      days: 0,
      actions: ['arrive'],
    );
    await start(tester);
    await openTab(tester);
    expect(find.text('Нужно ваше действие'), findsOneWidget);
    await tap(tester, find.byType(BookingCard));

    // Неполный код на сервер не уходит: число попыток ограничено.
    await tester.enterText(find.byType(TextField), '12');
    await tap(tester, find.text('Подтвердить приход'));
    expect(find.text('Введите 4 цифры'), findsOneWidget);
    expect(server.requests, isNot(contains('POST /bookings/1/arrive')));

    await tester.enterText(find.byType(TextField), '1111');
    await tap(tester, find.text('Подтвердить приход'));
    expect(find.textContaining('Осталось 4 попытки'), findsOneWidget);
    expect(booking['status'], 'accepted');

    await tester.enterText(find.byType(TextField), FakeServer.arrivalCode);
    await tap(tester, find.text('Подтвердить приход'));
    expect(booking['status'], 'working');
    expect(find.text('Приход засчитан вовремя'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await wait(tester);

    await tap(tester, find.text('Работа закончена'));
    await tap(tester, find.widgetWithText(AppButton, 'Работа закончена').last);
    expect(booking['status'], 'done');
    expect(find.text('Оставить отзыв'), findsNothing);
    await wait(tester);
  });

  testWidgets('клиент: мастер не пришёл', (tester) async {
    await server.signIn();
    final booking = server.addBooking(
      status: 'accepted',
      days: -1,
      actions: ['finish', 'no-show'],
    );
    await start(tester);
    await openTab(tester);
    await tap(tester, find.byType(BookingCard));
    await tap(tester, find.text('Мастер не пришёл'));
    await tap(tester, find.widgetWithText(AppButton, 'Назад'));
    expect(booking['status'], 'accepted');
    await tap(tester, find.text('Мастер не пришёл'));
    await tap(tester, find.widgetWithText(AppButton, 'Мастер не пришёл').last);
    expect(booking['status'], 'no_show');
    expect(find.text('Неявка учтена в рейтинге мастера'), findsOneWidget);
    expect(find.text('Записаться снова'), findsOneWidget);
    expect(find.text('Оставить отзыв'), findsNothing);
    await wait(tester);
  });

  testWidgets('календарь показывает записи выбранного дня', (tester) async {
    await server.signIn();
    server.addBooking(status: 'done', days: 0);
    await start(tester);
    await openTab(tester);
    expect(find.byType(BookingCard), findsOneWidget);
    final today = find.byKey(ValueKey(FakeServer.day(0)));
    await tap(tester, today);
    expect(find.byType(BookingCard), findsNWidgets(2));
    await tap(tester, today);
    expect(find.byType(BookingCard), findsOneWidget);
  });

  testWidgets('мастер видит, что повлияло на рейтинг', (tester) async {
    await server.signIn(form: form);
    server.addBooking(toMe: true, status: 'no_show', days: -1);
    for (final (kind, disputed, winner, delta) in [
      ('late', false, null, -0.12),
      ('no_show', true, null, null),
      ('no_show', true, 'master', null),
    ]) {
      server.ratingEvents.add({
        'bookingId': 1,
        'kind': kind,
        'about': '',
        'stars': 1,
        'at': FakeServer.day(-1).toIso8601String(),
        'clientName': 'Нигора',
        'counted': delta != null,
        'disputed': disputed,
        'winner': winner,
        'delta': delta,
      });
    }
    await start(tester);
    await tap(tester, find.text('Профиль'));
    await tap(tester, find.text('Мой рейтинг'));
    expect(find.text('Вы опоздали'), findsOneWidget);
    expect(find.text('−0,12'), findsOneWidget);
    expect(find.text('идёт спор'), findsOneWidget);
    expect(find.text('неявка снята'), findsOneWidget);
  });

  testWidgets('в роли клиента мастер всё равно видит заявки к себе', (
    tester,
  ) async {
    await server.signIn(form: form, role: UserRole.client);
    server.addBooking(toMe: true);
    await start(tester);
    await openTab(tester);
    expect(find.byType(BookingCard), findsNothing);
    await tap(tester, find.text('Ко мне, 1'));
    expect(find.text('Принять'), findsOneWidget);
  });

  testWidgets('нет связи: сначала ошибка, потом прежний список', (
    tester,
  ) async {
    await server.signIn();
    server
      ..addBooking()
      ..offline = true;
    await start(tester);
    await openTab(tester);
    expect(find.text('Нет связи с сервером'), findsWidgets);
    server.offline = false;
    await tap(tester, find.text('Повторить').last);
    expect(find.byType(BookingCard), findsOneWidget);
    server.offline = true;
    await wait(tester);
    expect(find.byType(BookingCard), findsOneWidget);
    expect(find.text('Нет связи с сервером'), findsWidgets);
  });

  test('после выхода чужих записей не видно', () async {
    await server.signIn();
    server.addBooking();
    await bookings.load();
    expect(bookings.list, hasLength(1));
    await session.signOut();
    expect(bookings.list, isNull);
  });

  testWidgets('расписание: часы и выходные', (tester) async {
    await server.signIn(form: form);
    server.addBooking(toMe: true, status: 'accepted');
    await start(tester);
    await tap(tester, find.text('Профиль'));
    await tap(tester, find.text('Моё расписание'));
    expect(find.byType(ScheduleScreen), findsOneWidget);

    // Понедельник теперь нерабочий.
    for (final window in ['9–12', '12–15', '15–18', '18–21']) {
      await tap(tester, find.widgetWithText(AppChip, window).first);
    }
    expect(find.text('Выходной'), findsOneWidget);

    AppCalendar calendar() => tester.widget(find.byType(AppCalendar));
    final booked = FakeServer.day(1);
    expect(calendar().isMarked!(booked), isTrue);
    expect(calendar().isEnabled(booked), isFalse);
    // Первый день, который можно закрыть.
    var free = FakeServer.day(2);
    while (!calendar().isEnabled(free)) {
      free = free.add(const Duration(days: 1));
    }
    if (find.byKey(ValueKey(free)).evaluate().isEmpty) {
      await tap(tester, find.byTooltip('Следующий месяц'));
    }
    await tap(tester, find.byKey(ValueKey(free)));
    expect(calendar().isSelected(free), isTrue);

    server.failWith = 'dayBooked';
    await tap(tester, find.text('Сохранить'));
    expect(find.textContaining('Уберите этот день'), findsOneWidget);
    expect(calendar().isSelected(free), isTrue, reason: 'правки остались');
    await wait(tester);

    await tap(tester, find.text('Сохранить'));
    expect(find.text('Изменения сохранены'), findsOneWidget);
    expect((server.schedule['hours'] as List).first, isEmpty);
    expect(server.schedule['daysOff'], [dayText(free)]);
    await wait(tester);
  });

  testWidgets('часы дня ползунком, перерыв остаётся', (tester) async {
    await start(tester);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    var hours = {9, 12, 15, 18};
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: app.localizationsDelegates,
        supportedLocales: app.supportedLocales,
        locale: const Locale('ru'),
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DayHours(
              weekday: 1,
              hours: hours,
              onChanged: (value) => setState(() => hours = value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final slider = find.byType(RangeSlider);
    void move(double start, double end) =>
        tester.widget<RangeSlider>(slider).onChanged!(RangeValues(start, end));

    // Настоящим пальцем: конец дня на одно окно раньше.
    final box = tester.getRect(slider);
    await tester.dragFrom(
      Offset(box.right - 24, box.center.dy),
      Offset(-(box.width - 48) / 4, 0),
    );
    await tester.pump();
    expect(hours, {9, 12, 15});
    expect(find.text('9–18'), findsOneWidget);

    await tester.tap(find.widgetWithText(AppChip, '12–15'));
    await tester.pump();
    expect(find.text('9–12, 15–18'), findsOneWidget);
    move(0, 4);
    await tester.pump();
    expect(hours, {9, 15, 18});

    // Свели ручки: выходной, и они стоят там, где их оставили.
    move(2, 2);
    await tester.pump();
    expect(hours, isEmpty);
    expect(tester.widget<RangeSlider>(slider).values, const RangeValues(2, 2));
    move(2, 3);
    await tester.pump();
    expect(hours, {15});
  });
}
