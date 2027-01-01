import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/calls.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/call/call_screen.dart';
import 'package:usta/screens/chat/chat_screen.dart';
import 'package:usta/screens/login/phone_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/call_host.dart';

import 'fake_server.dart';

/// Звонки: оба направления, все исходы и что остаётся в переписке.
void main() {
  late FakeServer server;

  setUp(() async => server = await FakeServer.install());

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool signedIn = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    if (signedIn) await server.signIn();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> callMaster(WidgetTester tester) async {
    await tap(tester, find.text('Жасур'));
    await tap(tester, find.text('Позвонить'));
  }

  Future<void> change(
    WidgetTester tester,
    String state, {
    String? status,
    bool lost = false,
  }) async {
    server.changeCall(state, status: status, lost: lost);
    await tester.pumpAndSettle();
  }

  testWidgets('звоню: гудки, ответ, таймер с начала разговора', (tester) async {
    await start(tester);
    await callMaster(tester);
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.text('Звоним'), findsOneWidget);
    expect(server.sounds.playing, 'ringback');

    // Пока не ответили, времени нет, сколько ни жди.
    await tester.pump(const Duration(seconds: 20));
    expect(calls.elapsed, Duration.zero);
    await change(tester, 'connecting');
    expect(find.text('Соединяемся'), findsOneWidget);
    expect(server.sounds.playing, isNull);
    expect(server.voice!.outgoing, isTrue);

    await change(tester, 'talking');
    expect(find.text('00:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 42));
    expect(find.text('00:42'), findsOneWidget);

    // Кнопки управляют настоящим микрофоном и динамиком.
    await tap(tester, find.text('Микрофон'));
    await tap(tester, find.text('Динамик'));
    expect((server.voice!.microphone, server.voice!.speaker), (false, true));

    await tap(tester, find.text('Завершить'));
    expect(find.byType(CallScreen), findsNothing);
    expect(server.voice!.isClosed, isTrue);
    expect(server.requests, contains('POST /calls/1/end'));
  });

  testWidgets('гостя просим войти, звонка нет', (tester) async {
    await start(tester, signedIn: false);
    await callMaster(tester);
    expect(find.byType(PhoneScreen), findsOneWidget);
    expect(server.requests, isNot(contains('POST /calls')));
  });

  testWidgets('чем кончается: причина на экране', (tester) async {
    await start(tester);
    await tap(tester, find.text('Жасур'));
    Future<void> expectEnd(String text) async {
      expect(find.text(text), findsOneWidget);
      expect(server.sounds.playing, isNull);
      await tap(tester, find.text('Закрыть'));
      expect(find.byType(CallScreen), findsNothing);
    }

    for (final (status, text) in [
      ('busy', 'Занято, говорит с другим'),
      ('offline', 'Сейчас не в приложении'),
    ]) {
      server.callRefusal = status;
      await tap(tester, find.text('Позвонить'));
      await expectEnd(text);
    }
    server.callRefusal = null;
    for (final (status, text) in [
      ('missed', 'Не отвечает'),
      ('declined', 'Не может говорить'),
    ]) {
      await tap(tester, find.text('Позвонить'));
      await change(tester, 'ended', status: status);
      await expectEnd(text);
    }

    await tap(tester, find.text('Позвонить'));
    await change(tester, 'connecting');
    await change(tester, 'talking');
    await change(tester, 'ended', status: 'done', lost: true);
    await expectEnd('Связь пропала');

    server.failWith = 'tooManyCalls';
    await tap(tester, find.text('Позвонить'));
    await expectEnd(
      'Слишком много звонков подряд. Напишите сообщение или позвоните позже',
    );

    // Без микрофона никого не беспокоим.
    server.hasMicrophone = false;
    final count = server.requests.where((r) => r == 'POST /calls').length;
    await tap(tester, find.text('Позвонить'));
    expect(server.requests.where((r) => r == 'POST /calls').length, count);
    await expectEnd('Нет доступа к микрофону');
  });

  testWidgets('собеседник закончил: экран закрывается сам', (tester) async {
    await start(tester);
    await callMaster(tester);
    await change(tester, 'connecting');
    await change(tester, 'talking');
    await change(tester, 'ended', status: 'done');
    expect(find.text('Звонок закончен'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(CallScreen), findsNothing);
    expect(find.byType(MasterScreen), findsOneWidget);
  });

  testWidgets('входящий поверх любого экрана: ответить', (tester) async {
    await start(tester);
    await tap(tester, find.text('Жасур'));
    server.ring(toMe: true, id: 5);
    await tester.pumpAndSettle();
    expect(find.text('Звонит вам'), findsOneWidget);
    expect(find.text('Нигора'), findsOneWidget);
    expect(server.sounds.playing, 'ring');
    // Случайное «Назад» звонок не сбрасывает.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Звонит вам'), findsOneWidget);

    await tap(tester, find.text('Ответить'));
    expect(server.requests, contains('POST /calls/1/accept'));
    expect(server.sounds.playing, isNull);
    expect(server.voice!.outgoing, isFalse);
    await change(tester, 'talking');
    expect(find.text('00:00'), findsOneWidget);
    await tap(tester, find.text('Завершить'));
    // Экран под звонком остался тем же.
    expect(find.byType(MasterScreen), findsOneWidget);
  });

  testWidgets('входящий: отклонить, не успел, ответил в другом окне', (
    tester,
  ) async {
    await start(tester);
    server.ring();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Отклонить'));
    expect(server.requests, contains('POST /calls/1/end'));
    expect(find.byType(CallScreen), findsNothing);

    for (final status in ['missed', 'cancelled', 'elsewhere']) {
      server.ring();
      await tester.pumpAndSettle();
      expect(find.byType(CallScreen), findsOneWidget);
      await change(tester, 'ended', status: status);
      expect(find.byType(CallScreen), findsNothing, reason: status);
      expect(server.sounds.playing, isNull);
    }

    server.hasMicrophone = false;
    server.ring();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Ответить'));
    expect(find.text('Нет доступа к микрофону'), findsOneWidget);
    expect(server.call, isNull);
    await tap(tester, find.text('Закрыть'));
  });

  testWidgets('разговор сворачивается в чат и возвращается', (tester) async {
    await start(tester);
    await callMaster(tester);
    await change(tester, 'connecting');
    await change(tester, 'talking');
    await tap(tester, find.text('Чат'));
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.byType(CallScreen), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('00:05'), findsOneWidget);

    // Телефон в шапке второго звонка не начинает.
    await tap(tester, find.byTooltip('Позвонить'));
    expect(find.byType(CallScreen), findsOneWidget);
    expect(server.requests.where((r) => r == 'POST /calls'), hasLength(1));

    // «Назад» сворачивает, из чата второй чат не открывается.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CallScreen), findsNothing);
    expect(calls.peer, isNotNull);
    await tap(tester, find.textContaining('00:0'));
    await tap(tester, find.text('Завершить'));
    expect(find.byType(ChatScreen), findsOneWidget);
  });

  testWidgets('связь прервалась: ищем, потом сдаёмся', (tester) async {
    await start(tester);
    await callMaster(tester);
    await change(tester, 'connecting');
    await change(tester, 'talking');
    server.voice!.onConnected!(false);
    await tester.pumpAndSettle();
    expect(find.text('Связь пропала, восстанавливаем'), findsOneWidget);
    server.voice!.onConnected!(true);
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    expect(find.text('00:20'), findsOneWidget);

    server.voice!.onConnected!(false);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text('Связь пропала'), findsOneWidget);
    expect(server.call, isNull);
    await tap(tester, find.text('Закрыть'));
  });

  testWidgets('соединение с сервером упало и вернулось', (tester) async {
    await start(tester);
    final first = server.callSocket!;
    await first.close();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(server.callSocket, isNot(first));
    // Позвонили, пока связи не было: узнаём при подключении.
    server.ring();
    await tester.pumpAndSettle();
    expect(find.text('Звонит вам'), findsOneWidget);
    await tap(tester, find.text('Отклонить'));
  });

  testWidgets('звонки в переписке: пропущенный красным', (tester) async {
    final chat = server.addChat();
    Map<String, dynamic> call(String status, [int seconds = 0]) => {
      'status': status,
      'seconds': seconds,
    };
    server
      ..addMessage(chat, '', mine: true, call: call('done', 65))
      ..addMessage(chat, '', mine: true, call: call('missed'))
      ..addMessage(chat, '', call: call('declined'))
      ..addMessage(chat, '', call: call('missed'));
    await start(tester);
    await tap(tester, find.text('Чаты'));
    // Последняя строка видна и в списке.
    expect(find.text('Пропущенный звонок'), findsOneWidget);
    await tap(tester, find.text('Пропущенный звонок'));
    expect(find.text('Звонок, 1:05'), findsOneWidget);
    expect(find.text('Не дозвонились'), findsOneWidget);
    expect(find.text('Звонок отклонён'), findsOneWidget);
    final missed = tester.widget<Text>(find.text('Пропущенный звонок').last);
    expect(missed.style!.color, AppColors.light.danger);
  });

  testWidgets('по телефону: только когда номер отдал сервер', (tester) async {
    await server.signIn();
    server
      ..addBooking(status: 'accepted')
      ..addBooking(status: 'pending', hour: 12)
      ..addBooking(status: 'accepted', hour: 15, body: {'phone': null});
    await start(tester);
    final items = [for (var id = 1; id <= 3; id++) id];
    for (final id in items) {
      final booking = await bookings.find(id);
      appNavigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => BookingScreen(booking)),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Позвонить по телефону'),
        id == 1 ? findsOneWidget : findsNothing,
      );
      if (id == 1) {
        await tap(tester, find.text('Позвонить по телефону'));
        expect('${server.opened.single}', 'tel:+998901112233');
      }
      appNavigator.currentState!.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('на боку человек и кнопки рядом', (tester) async {
    await start(tester, size: const Size(852, 393));
    await callMaster(tester);
    final avatar = tester.getRect(find.byType(AppAvatar).last);
    final button = tester.getRect(find.text('Завершить'));
    expect(avatar.right, lessThan(button.left));
    await tap(tester, find.text('Завершить'));
  });
}
