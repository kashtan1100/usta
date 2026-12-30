import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/calls.dart';
import 'package:usta/data/chats.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/models/chat.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/work.dart';
import 'package:usta/screens/call/call_screen.dart';
import 'package:usta/screens/chat/chat_screen.dart';
import 'package:usta/screens/chat/chat_view.dart';
import 'package:usta/screens/chats/chats_screen.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
    calls.end();
    chats.reset();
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

  Finder inChats(Finder finder) =>
      find.descendant(of: find.byType(ChatsScreen), matching: finder);

  testWidgets('отправленное видно в чате и первым в списке', (tester) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
    expect(find.text('Щиток готов, фото отправил'), findsOneWidget);

    await tap(tester, find.text('Бахтиёр'));
    await send(tester, '  Спасибо!  ');
    expect(find.text('Спасибо!'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );

    await tap(tester, find.byTooltip('Назад'));
    expect(find.text('Спасибо!'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Бахтиёр')).dy,
      lessThan(tester.getTopLeft(find.text('Алишер')).dy),
    );
  });

  testWidgets('Enter отправляет, пустое не отправляется', (tester) async {
    await start(tester);
    await openMaster(tester, 'Жасур');
    await tap(tester, find.text('Написать'));
    final chat = chats.withMaster(testMasters[3]);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(chat.messages, isEmpty);

    await tester.enterText(find.byType(TextField), 'Добрый день');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(chat.messages, hasLength(1));
    // Можно сразу печатать дальше.
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('открытый чат прочитан', (tester) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
    expect(find.byType(AppCountBadge), findsOneWidget);
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(AppCountBadge), findsNothing);
  });

  testWidgets('с мастером одна переписка, новая пустая', (tester) async {
    await start(tester);
    await openMaster(tester, 'Жасур');
    await tap(tester, find.text('Написать'));
    expect(find.text('Сообщений пока нет'), findsOneWidget);
    // Пока ничего не написали, в списке её нет.
    expect(chats.list, hasLength(3));

    await send(tester, 'Течёт кран');
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Написать'));
    expect(find.text('Течёт кран'), findsOneWidget);
    expect(chats.list, hasLength(4));
    expect(chats.list.first.master.name, 'Жасур');

    // Карточка работы есть там, где о ней спрашивают.
    expect(find.text('Вы спрашиваете о работе'), findsNothing);
  });

  testWidgets('из чата открывается работа', (tester) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.text('Вы спрашиваете о работе'));
    expect(find.byType(WorkScreen), findsOneWidget);
    expect(find.text('Ванная под ключ'), findsOneWidget);
  });

  testWidgets('отправка фото', (tester) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.byTooltip('Добавить фото'));
    await tap(tester, find.byType(AppImageButton).at(1));
    final last = chats.withMaster(testMasters[0]).messages.last;
    expect((last as PhotoMessage).photo, 'bathroom');
    await tap(tester, find.byTooltip('Назад'));
    expect(find.text('Фото'), findsOneWidget);
  });

  testWidgets('неотправленный текст не теряется', (tester) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
    await tap(tester, find.text('Алишер'));
    await tester.enterText(find.byType(TextField), 'Да, под');
    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Алишер'));
    expect(find.text('Да, под'), findsOneWidget);
  });

  testWidgets('клавиатура не закрывает поле и последнее сообщение', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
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
    chats.reset([]);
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
    await start(tester, size: const Size(1440, 900));
    await tap(tester, find.text('Чаты'));
    expect(find.text('Выберите чат'), findsOneWidget);
    expect(find.byType(AppCountBadge), findsOneWidget);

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
    await tap(tester, find.text('Чаты'));
    expect(find.text('Вчера'), findsOneWidget);
  });

  testWidgets('звонок: таймер, кнопки, запись в чате', (tester) async {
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

    await tap(tester, find.text('Написать'));
    expect(find.textContaining('Звонок, 4'), findsOneWidget);
  });

  testWidgets('из звонка в чат и обратно, звонок один', (tester) async {
    await start(tester);
    await tap(tester, find.text('Чаты'));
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
    expect(find.text('Сантехник, в сети'), findsOneWidget);
    // Отправленное из второго экрана чата не осталось в поле первого.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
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
    await server.signIn(
      form: const MasterForm(
        trades: {Trade.plumber},
        experience: Experience.from1to3,
        fullName: 'Шерзод Каримов',
        districts: 'Чиланзар',
        priceFrom: 150000,
      ),
    );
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
