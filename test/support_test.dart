import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/support.dart';
import 'package:usta/screens/blocked/blocked_screen.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/login/phone_screen.dart';
import 'package:usta/screens/photo/photo_screen.dart';
import 'package:usta/screens/support/new_ticket_screen.dart';
import 'package:usta/screens/support/support_screen.dart';
import 'package:usta/screens/support/ticket_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/support_card.dart';

import 'fake_photos.dart';
import 'fake_server.dart';
import 'fake_support.dart';

void main() {
  late FakeServer server;
  late FakePhotos photos;

  setUp(() async {
    server = await FakeServer.install();
    photos = FakePhotos.install();
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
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

  /// Поддержка на открытых экранах обновляется раз в 2, 5 и 10 секунд.
  Future<void> wait(WidgetTester tester, [int seconds = 11]) async {
    await tester.pump(Duration(seconds: seconds));
    await tester.pumpAndSettle();
  }

  Future<void> push(WidgetTester tester, Widget screen) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tap(tester, find.byTooltip('Отправить'));
  }

  final submit = find.widgetWithText(AppButton, 'Отправить');

  testWidgets('клиент пишет из профиля', (tester) async {
    await server.signIn();
    await start(tester);
    await tap(tester, find.text('Профиль'));
    await tap(tester, find.byType(SupportCard));
    expect(find.text('Обращений пока нет'), findsOneWidget);

    await tap(tester, find.text('Написать в поддержку'));
    await tap(tester, submit);
    expect(find.text('Опишите, что случилось'), findsOneWidget);
    expect(server.support.tickets, isEmpty);

    await tap(tester, find.text('Аккаунт'));
    await tester.enterText(find.byType(TextField), '  Не меняется имя ');
    await tap(tester, submit);
    expect(find.byType(TicketScreen), findsOneWidget);
    expect(find.text('Не меняется имя'), findsOneWidget);
    expect(find.text('Ждёт поддержку'), findsOneWidget);
    final ticket = server.support.tickets.single;
    expect((ticket.topic, ticket.side), ('account', 'client'));

    // «Назад» ведёт в список, а не в форму.
    await tester.pump(const Duration(seconds: 5));
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(SupportScreen), findsOneWidget);
    expect(find.text('Не меняется имя'), findsOneWidget);
  });

  testWidgets('гость сначала входит', (tester) async {
    await start(tester);
    await push(tester, const SupportScreen());
    expect(find.text('Написать в поддержку'), findsNothing);
    await tap(tester, find.text('Войти'));
    expect(find.byType(PhoneScreen), findsOneWidget);
  });

  testWidgets('из записи: тема, запись и фото уже с собой', (tester) async {
    await server.signIn();
    server.addBooking(status: 'no_show', days: -1);
    photos
      ..usesOwnCamera = false
      ..photo = await testPhotoBytes(tester, 40, 40);
    await start(tester);
    await tap(tester, find.text('Записи'));
    await tap(tester, find.text('История').last);
    await tap(tester, find.text('Течёт кран на кухне').first);
    expect(find.byType(BookingScreen), findsOneWidget);
    await tap(tester, find.byType(AskSupportCard));

    AppChip chip(String label) =>
        tester.widget(find.widgetWithText(AppChip, label));
    expect(chip('Неявка или опоздание').selected, isTrue);
    await tester.enterText(find.byType(TextField), 'Мастер не приехал');
    await tap(tester, find.byType(AppPhotoButton));
    await tap(tester, find.text('Выбрать из фото'));
    await tap(tester, find.byType(AppPhotoButton));
    await tap(tester, find.text('Выбрать из фото'));
    await tap(tester, find.byTooltip('Убрать фото').first);
    expect(find.byType(AppPhoto), findsOneWidget);
    await tap(tester, submit);

    final ticket = server.support.tickets.single;
    expect((ticket.topic, ticket.booking!['id']), ('noShow', 1));
    expect(ticket.messages.map((m) => m['photo']), [
      null,
      FakeServer.photoName(1),
    ]);
    await tap(tester, find.byType(AppPhoto));
    expect(find.byType(PhotoScreen), findsOneWidget);
    await tap(tester, find.byTooltip('Назад'));

    // Второй раз о той же записи: предлагаем прежнее.
    await tester.pump(const Duration(seconds: 5));
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.byType(AskSupportCard));
    expect(find.text('По этой записи уже есть обращение'), findsOneWidget);
    await tap(tester, find.byType(TicketCard));
    expect(find.byType(TicketScreen), findsOneWidget);
  });

  testWidgets('ответ потерялся: повтор не создаёт второе', (tester) async {
    await server.signIn();
    await start(tester);
    await push(tester, const NewTicketScreen());
    await tester.enterText(find.byType(TextField), 'Не работает карта');
    server.support.loseAnswer = true;
    await tap(tester, submit);
    expect(find.text('Нет связи с сервером'), findsOneWidget);
    expect(find.text('Не работает карта'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tap(tester, submit);
    expect(find.byType(TicketScreen), findsOneWidget);
    expect(server.support.tickets, hasLength(1));

    // И с сообщением так же.
    server.support.loseAnswer = true;
    await send(tester, 'Ещё вопрос');
    await wait(tester, 3);
    expect(find.text('Ещё вопрос'), findsOneWidget);
    expect(find.text('Повторить'), findsNothing);
    expect(server.support.tickets.single.messages, hasLength(2));
  });

  testWidgets('отказ сервера объясняем словами', (tester) async {
    await server.signIn();
    await start(tester);
    await push(tester, const NewTicketScreen());
    await tester.enterText(find.byType(TextField), 'Вопрос');
    server.failWith = 'tooManyOpenTickets';
    await tap(tester, submit);
    expect(find.text('Что-то пошло не так'), findsNothing);
    expect(find.byType(NewTicketScreen), findsOneWidget);
  });

  testWidgets('ответ виден в меню, в чатах и с именем', (tester) async {
    await server.signIn();
    final ticket = server.support.add();
    await start(tester);
    expect(find.byType(AppCountBadge), findsNothing);
    server.support.reply(ticket, 'Проверяем, подождите');
    await wait(tester);
    expect(find.byType(AppCountBadge), findsOneWidget);

    await tap(tester, find.text('Чаты'));
    expect(find.text('1 новый ответ'), findsOneWidget);
    await tap(tester, find.byType(SupportCard));
    expect(find.text('Ждёт вас'), findsOneWidget);
    await tap(tester, find.byType(TicketCard));
    expect(find.text('Азиз'), findsOneWidget);
    expect(find.text('Азиз. Ждёт вас'), findsOneWidget);
    expect(ticket.unread, 0);
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(AppCountBadge), findsNothing);
  });

  testWidgets('закрыли, написали ещё: открылось снова', (tester) async {
    await server.signIn();
    final ticket = server.support.add();
    await start(tester);
    await support.load();
    await push(tester, TicketScreen(support.list.single));
    await tap(tester, find.text('Вопрос решён'));
    expect(ticket.state, 'closed');
    expect(find.textContaining('Обращение закрыто'), findsOneWidget);
    expect(find.text('Вопрос решён'), findsNothing);
    await send(tester, 'Снова не приходит');
    expect(ticket.state, 'support');
    expect(find.textContaining('Обращение закрыто'), findsNothing);
  });

  testWidgets('фото в переписке: не ушло и повтор', (tester) async {
    await server.signIn();
    final ticket = server.support.add();
    photos
      ..usesOwnCamera = false
      ..photo = await testPhotoBytes(tester, 40, 40);
    await start(tester);
    await support.load();
    await push(tester, TicketScreen(support.list.single));
    server.failWith = 'tooBig';
    await tap(tester, find.byTooltip('Добавить фото'));
    await tap(tester, find.text('Снять на камеру'));
    expect(find.text('Повторить'), findsOneWidget);
    await tap(tester, find.text('Повторить'));
    expect(ticket.messages.last['photo'], FakeServer.photoName(1));
    expect(find.byType(AppPhoto), findsOneWidget);
  });

  testWidgets('длинный список и нет связи', (tester) async {
    await server.signIn();
    for (var i = 1; i <= FakeSupport.pageSize + 1; i++) {
      server.support.add(text: 'Вопрос $i');
    }
    await start(tester);
    server.offline = true;
    support.reset();
    await push(tester, const SupportScreen());
    expect(find.text('Нет связи с сервером'), findsOneWidget);
    server.offline = false;
    await tap(tester, find.text('Повторить'));
    expect(find.text('Вопрос 1'), findsNothing);
    await tap(tester, find.text('Показать ещё'));
    expect(find.text('Вопрос 1'), findsOneWidget);
    expect(find.text('Показать ещё'), findsNothing);
    await wait(tester, 6);
    expect(find.text('Вопрос 1'), findsOneWidget);
  });

  testWidgets('доступ закрыли и вернули', (tester) async {
    await server.signIn();
    await start(tester);
    await tap(tester, find.text('Профиль'));
    server.me!['blocked'] = {
      'until': DateTime.utc(2031, 1, 5, 9).toIso8601String(),
      'reason': 'Грубость в переписке',
    };
    // Первый же отказ сервера закрывает экраны.
    await tester.enterText(find.byType(TextField).first, 'Лола');
    await tap(tester, find.text('Сохранить'));
    expect(find.byType(BlockedScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.text('Грубость в переписке'), findsOneWidget);
    expect(find.textContaining('До 5 января 2031'), findsOneWidget);
    expect(find.text('Сменить роль'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tap(tester, find.byType(SupportCard));
    await tap(tester, find.text('Написать в поддержку'));
    await tester.enterText(find.byType(TextField), 'Это ошибка');
    await tap(tester, submit);
    expect(server.support.tickets, hasLength(1));
    await tester.pump(const Duration(seconds: 5));
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(BlockedScreen), findsOneWidget);

    server.me!['blocked'] = null;
    await wait(tester, 31);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('закрыто без срока, видно сразу при запуске', (tester) async {
    await server.signIn();
    server.me!['blocked'] = {'until': null, 'reason': 'Обман'};
    await start(tester);
    expect(find.text('Без срока'), findsOneWidget);
    await tap(tester, find.text('Выйти'));
    await tap(tester, find.text('Выйти').last);
    expect(find.byType(BlockedScreen), findsNothing);
  });
}
