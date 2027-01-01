import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usta/app.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/auth.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/account.dart';
import 'package:usta/models/user_role.dart';
import 'package:usta/screens/login/phone_screen.dart';

import 'fake_server.dart';

/// Кто вошёл, остаётся вошедшим, пока сам не выйдет. Здесь каждая причина,
/// по которой человека могло выкинуть.
void main() {
  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
    await server.signIn();
  });
  // Повтор запроса не должен пережить свой тест.
  tearDown(() => session.reset());

  Future<String?> savedToken() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    return storage.getString('token');
  }

  Future<void> store(String key, String? value) async {
    final storage = await SharedPreferences.getInstance();
    await (value == null ? storage.remove(key) : storage.setString(key, value));
  }

  test('запись аккаунта от другой версии: вход остаётся', () async {
    for (final old in ['{"id":"старый вид"}', 'не json', '[]', null]) {
      await store('account', old);
      await FakeServer.restart();
      expect(session.account?.id, 999, reason: '$old');
      expect(await savedToken(), 'token');
    }
  });

  testWidgets('то же без связи: ключ цел, сервер спрашиваем снова', (
    tester,
  ) async {
    await store('account', 'не json');
    server.offline = true;
    await FakeServer.restart();
    expect((session.isWaiting, session.isSignedIn), (true, false));
    expect(session.role, UserRole.client);
    expect(await savedToken(), 'token');
    await tester.pump(const Duration(seconds: 2));
    expect(session.isWaiting, isTrue);
    server.offline = false;
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(session.account?.id, 999);
  });

  testWidgets('вход сохранён, связи нет: код заново не просим', (tester) async {
    await store('account', null);
    server.offline = true;
    await FakeServer.restart();
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    expect(find.text('Вход сохранён'), findsOneWidget);
    expect(find.text('Вы ещё не вошли'), findsNothing);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneScreen), findsNothing);
    server.offline = false;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(session.isSignedIn, isTrue);
    expect(find.text('Вход сохранён'), findsNothing);
  });

  test('сбой, обрыв и чужой сервер не выкидывают', () async {
    http.Response answer(String body, int status) =>
        http.Response.bytes(utf8.encode(body), status);
    final cases = {
      'сбой': answer('{"error":"server"}', 500),
      'не JSON': answer('<html>Войдите в сеть</html>', 200),
      'чужой 401': answer('Unauthorized', 401),
      'чужой 401 в JSON': answer('{"error":"unauthorized"}', 401),
      'наш код, но не 401': answer(
        '{"error":"unauthorized","session":"none"}',
        502,
      ),
      'блокировка': answer('{"error":"blocked","until":null}', 403),
      'не тот ответ': answer('{"hello":1}', 200),
      'список': answer('[]', 200),
    };
    for (final MapEntry(key: name, value: response) in cases.entries) {
      server.answerWith = (_) => response;
      await session.refresh();
      await expectLater(
        session.setName('Нигора'),
        throwsA(isA<ApiException>()),
        reason: name,
      );
      expect(session.isSignedIn, isTrue, reason: name);
      expect(await savedToken(), 'token', reason: name);
    }
    server.answerWith = null;
    server.offline = true;
    await session.refresh();
    expect(await savedToken(), 'token');
  });

  test('сервер точно сказал, что ключа нет: просим войти', () async {
    server.failWith = 'unauthorized';
    await session.refresh();
    expect((session.isSignedIn, session.isWaiting), (false, false));
    expect(session.role, UserRole.client);
    expect(await savedToken(), isNull);
  });

  test('в соседней вкладке вошли заново: новый ключ не стираем', () async {
    session.reset();
    SharedPreferences.setMockInitialValues({
      'role': 'client',
      'token': 'старый',
      'account': jsonEncode(server.me),
    });
    await session.restore();
    // Память этой вкладки об этом не знает.
    await store('token', 'token');
    await session.refresh();
    expect(session.token, 'token');
    expect(session.isSignedIn, isTrue);
    expect(await savedToken(), 'token');
  });

  test('код подошёл, а ответ не разобрать: ключ уже сохранён', () async {
    await session.signOut();
    final login = await Auth.start(LoginProvider.telegram);
    server.answerWith = (_) =>
        http.Response('{"token":"token","me":{"id":"?"}}', 200);
    await expectLater(
      session.signIn(login, FakeServer.code),
      throwsA(isA<ApiException>()),
    );
    expect(await savedToken(), 'token');
    server.answerWith = null;
    await FakeServer.restart();
    expect(session.isSignedIn, isTrue);
  });

  testWidgets('звонкам отказали, а вход в силе: подключимся снова', (
    tester,
  ) async {
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    final first = server.callSocket!;
    first.isRejected = true;
    await first.close();
    await tester.pumpAndSettle();
    expect(session.isSignedIn, isTrue);
    expect(server.callSocket, same(first));
    await tester.pump(const Duration(minutes: 1));
    expect(server.callSocket, isNot(same(first)));
    // Закрываем приложение: иначе останется соединение.
    await tester.pumpWidget(const SizedBox());
  });
}
