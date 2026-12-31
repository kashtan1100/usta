import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/calls.dart';
import 'package:usta/data/chats.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/user_role.dart';
import 'package:usta/models/work.dart';
import 'package:usta/screens/call/call_screen.dart';
import 'package:usta/screens/chat/chat_screen.dart';
import 'package:usta/screens/chat/chat_view.dart';
import 'package:usta/screens/chats/chats_screen.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/login/phone_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
    calls.end();
  });

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openMaster(WidgetTester tester, String name) async {
    await tester.ensureVisible(find.text(name));
    await tester.pumpAndSettle();
    await tap(tester, find.text(name));
    expect(find.byType(MasterScreen), findsOneWidget);
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tap(tester, find.byTooltip('Отправить'));
  }

  /// Чат обновляется раз в две секунды, список раз в пять.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  /// Вошёл клиент с тремя переписками, открыты «Чаты».
  Future<void> startWithChats(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    await server.signIn();
    server.addClientChats();
    await start(tester, size: size);
    await tap(tester, find.text('Чаты'));
  }

  String input(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  const form = MasterForm(
    trades: {Trade.plumber},
    experience: Experience.from1to3,
    fullName: 'Шерзод Каримов',
    districts: 'Чиланзар',
    priceFrom: 150000,
  );

  Finder inChats(Finder finder) =>
      find.descendant(of: find.byType(ChatsScreen), matching: finder);

  testWidgets('отправленное видно в чате и первым в списке', (tester) async {
    await startWithChats(tester);
    expect(find.text('Щиток готов, фото отправил'), findsOneWidget);

    await tap(tester, find.text('Бахтиёр'));
    await send(tester, '  Спасибо!  ');
    expect(find.text('Спасибо!'), findsOneWidget);
    expect(find.text('Отправляем'), findsNothing);
    expect(input(tester), '');
    expect(server.chats[1].messages.last['text'], 'Спасибо!');

    await tap(tester, find.byTooltip('Назад'));
    expect(find.text('Спасибо!'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Бахтиёр')).dy,
      lessThan(tester.getTopLeft(find.text('Алишер')).dy),
    );
  });

  testWidgets('Enter отправляет, пустое не отправляется', (tester) async {
    await server.signIn();
    await start(tester);
    await openMaster(tester, 'Жасур');
    await tap(tester, find.text('Написать'));

    await tester.enterText(find.byType(TextField), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(server.chats, isEmpty);

    await tester.enterText(find.byType(TextField), 'Добрый день');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(server.chats.single.messages, hasLength(1));
    // Можно сразу печатать дальше.
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('открытый чат прочитан, и на сервере тоже', (tester) async {
    await startWithChats(tester);
    // В списке и в меню.
    expect(find.byType(AppCountBadge), findsNWidgets(2));
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(AppCountBadge), findsNothing);
    expect(server.chats.last.unread, 0);
    await wait(tester);
    expect(find.byType(AppCountBadge), findsNothing);
  });

  testWidgets('новое сообщение приходит само', (tester) async {
    await startWithChats(tester);
    final alisher = server.chats.last;
    await tap(tester, find.text('Алишер'));
    server.addMessage(alisher, 'Буду через час');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Буду через час'), findsOneWidget);
    expect(alisher.unread, 0);

    // Чужое пришло раньше, чем ушло своё: не теряется.
    server.addMessage(alisher, 'Уже выехал');
    await send(tester, 'Жду');
    await wait(tester);
    expect(
      tester.getTopLeft(find.text('Уже выехал')).dy,
      lessThan(tester.getTopLeft(find.text('Жду')).dy),
    );

    // Из другого раздела видно в меню.
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Главная'));
    server.addMessage(alisher, 'Стою у двери');
    await wait(tester);
    expect(find.byType(AppCountBadge), findsOneWidget);
    expect(alisher.unread, 1);
  });

  testWidgets('с мастером одна переписка, новая пустая', (tester) async {
    await server.signIn();
    server.addClientChats();
    await start(tester);
    await openMaster(tester, 'Жасур');
    await tap(tester, find.text('Написать'));
    expect(find.text('Сообщений пока нет'), findsOneWidget);
    // Пока ничего не написали, в списке её нет.
    expect(chats.list(toMe: false), hasLength(3));

    await send(tester, 'Течёт кран');
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Написать'));
    expect(find.text('Течёт кран'), findsOneWidget);
    expect(chats.list(toMe: false), hasLength(4));
    expect(chats.list(toMe: false).first.peer.name, 'Жасур');

    // Карточка работы есть там, где о ней спрашивают.
    expect(find.text('Вы спрашиваете о работе'), findsNothing);
  });

  testWidgets('гость входит при отправке, набранное не теряется', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
    expect(find.text('Войдите, чтобы видеть чаты'), findsOneWidget);
    await tap(tester, find.text('Главная'));
    await openMaster(tester, 'Жасур');
    await tap(tester, find.text('Написать'));
    await send(tester, 'Течёт кран');
    expect(find.byType(PhoneScreen), findsOneWidget);

    // Передумал: текст на месте.
    await tap(tester, find.byTooltip('Назад'));
    expect(input(tester), 'Течёт кран');
    expect(server.chats, isEmpty);

    await tap(tester, find.byTooltip('Отправить'));
    await tester.enterText(find.byType(TextField), '901234567');
    await tap(tester, find.text('Получить код'));
    await tester.enterText(find.byType(TextField), FakeServer.code);
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(input(tester), '');
    expect(find.text('Течёт кран'), findsOneWidget);
    expect(server.chats.single.messages.single['text'], 'Течёт кран');
  });

  testWidgets('не ушло: видно, можно повторить или убрать', (tester) async {
    await startWithChats(tester);
    final alisher = server.chats.last;
    await tap(tester, find.text('Алишер'));
    server.offline = true;
    await send(tester, 'Первое');
    await send(tester, 'Второе');
    expect(find.textContaining('Не отправлено. Нет связи'), findsNWidgets(2));
    await tap(tester, find.text('Удалить').first);
    expect(find.text('Второе'), findsNothing);

    await tap(tester, find.byTooltip('Назад'));
    expect(find.text('Не отправлено: Первое'), findsOneWidget);
    await tap(tester, find.text('Алишер'));
    server.offline = false;
    await tap(tester, find.text('Повторить'));
    expect(find.textContaining('Не отправлено'), findsNothing);
    expect(alisher.messages.last['text'], 'Первое');
    expect(alisher.messages, hasLength(5));

    server.failWith = 'tooManyMessages';
    await send(tester, 'Третье');
    expect(find.textContaining('Подождите минуту'), findsOneWidget);
  });

  testWidgets('ответ потерялся, а сообщение дошло: второго нет', (
    tester,
  ) async {
    await startWithChats(tester);
    final alisher = server.chats.last;
    await tap(tester, find.text('Алишер'));
    server.loseAnswer = true;
    await send(tester, 'Один раз');
    server.loseAnswer = false;
    await tap(tester, find.text('Повторить'));
    expect(alisher.messages, hasLength(5));

    server.loseAnswer = true;
    await send(tester, 'И это');
    // Повторять не пришлось: пришло с обновлением.
    await wait(tester);
    expect(find.textContaining('Не отправлено'), findsNothing);
    expect(find.text('И это'), findsOneWidget);
    expect(alisher.messages, hasLength(6));
  });

  testWidgets('длинная переписка загружается частями', (tester) async {
    await server.signIn();
    final chat = server.addChat();
    for (var i = 1; i <= 45; i++) {
      server.addMessage(chat, 'Номер $i', mine: i.isEven);
    }
    await start(tester);
    await tap(tester, find.text('Чаты'));
    await tap(tester, find.text('Жасур'));
    expect(find.text('Номер 45'), findsOneWidget);
    final mine = chats.list(toMe: false).single;
    expect(mine.messages, hasLength(20));
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 900));
      await tester.pumpAndSettle();
    }
    expect(mine.messages, hasLength(45));
    expect(find.text('Номер 1'), findsOneWidget);
    expect(find.text('Показать ещё'), findsNothing);
  });

  testWidgets('нет связи и загрузка', (tester) async {
    await server.signIn();
    server
      ..addClientChats()
      ..offline = true;
    await start(tester);
    await tap(tester, find.text('Чаты'));
    expect(inChats(find.text('Нет связи с сервером')), findsOneWidget);
    server.offline = false;
    await tap(tester, inChats(find.text('Повторить')));
    expect(find.text('Алишер'), findsWidgets);

    server.offline = true;
    await tap(tester, inChats(find.text('Алишер')));
    expect(find.text('Нет связи с сервером'), findsOneWidget);
    server.offline = false;
    await tap(tester, find.text('Повторить'));
    expect(find.text('Приеду на замер, это бесплатно.'), findsOneWidget);
  });

  testWidgets('мастер: клиенты и мастера на разных вкладках', (tester) async {
    await server.signIn(form: form);
    server.addClientChats();
    final nigora = server.addChat(toMe: true, id: 5);
    server.addMessage(nigora, 'Вы свободны завтра?');
    // Имя клиент мог не указать.
    server.addMessage(server.addChat(toMe: true, id: 6, name: ''), 'Алло');
    await start(tester);
    // Два от Алишера и по одному от клиентов.
    expect(find.text('4'), findsOneWidget);
    await tap(tester, find.text('Чаты'));
    expect(find.text('С клиентами, 2'), findsOneWidget);
    expect(find.text('Клиент'), findsOneWidget);
    expect(inChats(find.text('Алишер')), findsNothing);

    await tap(tester, find.text('Нигора'));
    // Звонить клиенту нечем, номера его мы не показываем.
    expect(find.byTooltip('Позвонить'), findsNothing);
    await send(tester, 'Свободен');
    expect(nigora.messages.last['mine'], isTrue);
    await tap(tester, find.byTooltip('Назад'));
    expect(find.text('С клиентами, 1'), findsOneWidget);

    await tap(tester, find.text('С мастерами, 2'));
    expect(inChats(find.text('Алишер')), findsOneWidget);
    expect(find.text('Нигора'), findsNothing);
  });

  testWidgets('мастер пишет клиенту из записи', (tester) async {
    await server.signIn(form: form);
    server.addBooking(toMe: true);
    await start(tester);
    await tap(tester, find.text('Чаты'));
    expect(find.text('Чатов пока нет'), findsOneWidget);
    expect(find.text('Найти мастера'), findsNothing);
    await tap(tester, find.text('Записи'));
    await tester.ensureVisible(find.text('Нигора'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Нигора'));
    await tester.ensureVisible(find.text('Написать'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Написать'));
    expect(
      find.text('Напишите клиенту, если нужно что-то уточнить'),
      findsOneWidget,
    );
    await send(tester, 'Какой у вас кран?');
    expect(server.requests, contains('POST /chats/client/5/messages'));
  });

  testWidgets('вышли: чужой человек переписок и черновиков не видит', (
    tester,
  ) async {
    await startWithChats(tester);
    await tap(tester, find.text('Алишер'));
    await tester.enterText(find.byType(TextField), 'Личное');
    await tap(tester, find.byTooltip('Назад'));
    await session.signOut();
    await tester.pumpAndSettle();
    await session.setRole(UserRole.client);
    await tester.pumpAndSettle();
    expect(chats.list(toMe: false), isEmpty);
    expect(chats.unreadCount, 0);
    await openMaster(tester, 'Алишер');
    await tap(tester, find.text('Написать'));
    expect(find.text('Личное'), findsNothing);
  });

  testWidgets('из чата открывается работа', (tester) async {
    await startWithChats(tester);
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.text('Вы спрашиваете о работе'));
    expect(find.byType(WorkScreen), findsOneWidget);
    expect(find.text('Ванная под ключ'), findsOneWidget);
  });

  testWidgets('отправка фото', (tester) async {
    await startWithChats(tester);
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.byTooltip('Добавить фото'));
    await tap(tester, find.byType(AppImageButton).at(1));
    expect(server.chats.last.messages.last['photo'], 'bathroom');
    await tap(tester, find.byTooltip('Назад'));
    expect(find.text('Фото'), findsOneWidget);
  });

  testWidgets('неотправленный текст не теряется', (tester) async {
    await startWithChats(tester);
    await tap(tester, find.text('Алишер'));
    await tester.enterText(find.byType(TextField), 'Да, под');
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Алишер'));
    expect(find.text('Да, под'), findsOneWidget);

    // Вход устарел: войдёт снова, и текст на месте.
    server.failWith = 'unauthorized';
    await tap(tester, find.byTooltip('Отправить'));
    expect(session.isSignedIn, isFalse);
    expect(find.text('Да, под'), findsOneWidget);
    await tap(tester, find.text('Повторить'));
    expect(find.byType(PhoneScreen), findsOneWidget);
  });

  testWidgets('клавиатура не закрывает поле и последнее сообщение', (
    tester,
  ) async {
    await startWithChats(tester);
    await tap(tester, find.text('Алишер'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField));
    expect(field.bottom, lessThanOrEqualTo(844 - 336));
    expect(
      tester.getRect(find.textContaining('Приеду на замер')).bottom,
      lessThan(field.top),
    );
  });

  testWidgets('чатов нет: можно вернуться к мастерам', (tester) async {
    await server.signIn();
    await start(tester);
    await tap(tester, find.text('Чаты'));
    expect(find.text('Чатов пока нет'), findsOneWidget);
    await tap(tester, find.text('Найти мастера'));
    expect(find.text('Мастера рядом'), findsOneWidget);
  });

  testWidgets('системное «Назад» из чатов ведёт на главную', (tester) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Мастера рядом'), findsOneWidget);
  });

  testWidgets('на компьютере список и чат рядом', (tester) async {
    await startWithChats(tester, size: const Size(1440, 900));
    expect(find.text('Выберите чат'), findsOneWidget);
    expect(find.byType(AppCountBadge), findsNWidgets(2));

    await tap(tester, find.text('Алишер'));
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.byType(ChatView), findsOneWidget);
    expect(find.byType(AppCountBadge), findsNothing);
    await send(tester, 'Подойдёт');
    // В переписке и в списке.
    expect(find.text('Подойдёт'), findsNWidgets(2));

    // Другой чат, и обратно на главную: открытый чат остаётся.
    await tap(tester, inChats(find.text('Дильшод')));
    expect(find.text('Вчера'), findsOneWidget);
    await tap(tester, find.text('Главная'));

    // Чат спрятан: новое сообщение не прочитано, пока на него не посмотрели.
    server.addMessage(server.chats.first, 'Вы где?');
    await wait(tester);
    expect(server.chats.first.unread, 1);
    expect(find.byType(AppCountBadge), findsOneWidget);
    await tap(tester, find.text('Чаты'));
    await wait(tester);
    expect(find.text('Вчера'), findsOneWidget);
    expect(server.chats.first.unread, 0);
    expect(find.byType(AppCountBadge), findsNothing);
  });

  testWidgets('звонок: таймер, кнопки, в чате о нём ничего', (tester) async {
    await server.signIn();
    await start(tester);
    await openMaster(tester, 'Жасур');
    await tap(tester, find.text('Позвонить'));
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 42));
    expect(find.text('00:42'), findsOneWidget);

    await tap(tester, find.text('Микрофон'));
    await tap(tester, find.text('Динамик'));
    expect((calls.microphone, calls.speaker), (false, true));

    await tap(tester, find.text('Завершить'));
    expect(find.byType(CallScreen), findsNothing);
    expect(calls.master, isNull);
    final elapsed = calls.elapsed;
    await tester.pump(const Duration(seconds: 10));
    expect(calls.elapsed, elapsed);

    // Звонок ненастоящий, поэтому и отметки нет.
    await tap(tester, find.text('Написать'));
    expect(find.textContaining('Звонок'), findsNothing);
    expect(find.text('Сообщений пока нет'), findsOneWidget);
  });

  testWidgets('из звонка в чат и обратно, звонок один', (tester) async {
    await startWithChats(tester);
    await tap(tester, find.text('Алишер'));
    await tester.enterText(find.byType(TextField), 'Перезвоню');
    await tap(tester, find.byTooltip('Позвонить'));
    await tap(tester, find.text('Чат'));
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('Звонок, 0:0'), findsOneWidget);
    await tap(tester, find.byTooltip('Отправить'));

    // Телефон в шапке возвращает к тому же звонку.
    await tap(tester, find.byTooltip('Позвонить'));
    expect(find.byType(CallScreen), findsOneWidget);
    expect(calls.elapsed, greaterThanOrEqualTo(const Duration(seconds: 5)));

    // Системное «Назад» тоже завершает звонок.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls.master, isNull);
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('Сантехник'), findsOneWidget);
    // Отправленное из второго экрана чата не осталось в поле первого.
    expect(input(tester), '');
    expect(find.text('Перезвоню'), findsOneWidget);
  });

  testWidgets('звонок на боку стоит по центру', (tester) async {
    await start(tester, size: const Size(852, 393));
    await openMaster(tester, 'Жасур');
    await tester.ensureVisible(find.text('Позвонить'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Позвонить'));
    final top = tester.getRect(find.byType(AppAvatar)).top;
    final bottom = tester.getRect(find.textContaining('00:0')).bottom;
    expect(top, closeTo(393 - bottom, 2));
    await tap(tester, find.text('Завершить'));
  });

  testWidgets('себе не звонят, не пишут и не шлют заявок', (tester) async {
    await server.signIn(form: form);
    await session.publishWork(
      const Work(
        title: 'Душевая',
        category: 'Ванные',
        image: 'shower',
        term: Duration(days: 5),
        price: 9000000,
        done: [],
      ),
    );
    await start(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    await openMaster(tester, 'Шерзод Каримов');
    for (final label in ['Позвонить', 'Написать', 'Позвать мастера']) {
      expect(
        tester
            .widget<AppButton>(find.widgetWithText(AppButton, label))
            .onPressed,
        isNull,
      );
    }
    await tester.ensureVisible(find.text('Душевая'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Душевая'));
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Хочу так же'))
          .onPressed,
      isNull,
    );
  });
}
