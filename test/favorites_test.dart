import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/favorites.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/session.dart';
import 'package:usta/screens/login/phone_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/master_card.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;

  setUp(() async => server = await FakeServer.install());

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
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

  Finder heart(String master, {bool added = false}) => find.descendant(
    of: find.widgetWithText(MasterCard, master),
    matching: find.byTooltip(added ? 'Убрать из избранного' : 'В избранное'),
  );

  testWidgets('гость входит, и нажатие выполняется само', (tester) async {
    await start(tester);
    await tap(tester, heart('Жасур'));
    expect(find.byType(PhoneScreen), findsOneWidget);
    expect(server.favorites, isEmpty);

    await tester.enterText(find.byType(EditableText), '901234567');
    await tap(tester, find.text('Получить код'));
    await tester.enterText(find.byType(EditableText), FakeServer.code);
    await tester.pumpAndSettle();
    expect(server.favorites, [3]);
    expect(heart('Жасур', added: true), findsOneWidget);
  });

  testWidgets('гость передумал входить: ничего не добавилось', (tester) async {
    await start(tester);
    await tap(tester, heart('Жасур'));
    await tap(tester, find.byTooltip('Назад'));
    expect(heart('Жасур'), findsOneWidget);
    expect(server.favorites, isEmpty);
  });

  testWidgets('список: добавили, открыли, убрали на странице мастера', (
    tester,
  ) async {
    await server.signIn();
    await start(tester);
    await tap(tester, find.text('Избранное'));
    expect(find.text('В избранном пока никого'), findsOneWidget);
    await tap(tester, find.text('Найти мастера'));

    await tap(tester, heart('Жасур'));
    await tap(tester, heart('Алишер'));
    expect(server.favorites, [0, 3]);
    await tap(tester, find.text('Избранное'));
    expect(find.byType(MasterCard), findsNWidgets(2));

    await tap(tester, find.text('Жасур'));
    expect(find.byType(MasterScreen), findsOneWidget);
    await tap(tester, find.byTooltip('Убрать из избранного').first);
    expect(server.favorites, [0]);
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(MasterCard), findsOneWidget);
  });

  testWidgets('сервер отказал: сердечко возвращается', (tester) async {
    await server.signIn();
    await start(tester);
    server.offline = true;
    await tap(tester, heart('Жасур'));
    expect(favorites.contains(3), isFalse);
    expect(heart('Жасур'), findsOneWidget);
    expect(find.text('Нет связи с сервером'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('гостю в разделе предлагают войти', (tester) async {
    await start(tester);
    await tap(tester, find.text('Избранное'));
    expect(find.text('Войдите, чтобы сохранять мастеров'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Войти'), findsOneWidget);
  });

  test('быстрые нажатия: на сервере остаётся последнее', () async {
    await server.signIn();
    await favorites.load();
    await Future.wait([
      favorites.set(3, add: true),
      favorites.set(3, add: false),
      favorites.set(1, add: true),
    ]);
    expect(server.favorites, [1]);
    expect(favorites.ids, [1]);
  });

  test('после выхода чужого избранного не видно', () async {
    server.favorites = [2];
    await server.signIn();
    await favorites.load();
    expect(favorites.ids, [2]);
    await session.signOut();
    expect(favorites.ids, isNull);
    expect(favorites.contains(2), isFalse);
  });

  test('отказ сервера это ошибка', () async {
    await server.signIn();
    await favorites.load();
    server.failWith = 'notFound';
    final sending = favorites.set(3, add: true);
    // Видно сразу, ответа ещё нет.
    expect(favorites.contains(3), isTrue);
    await expectLater(sending, throwsA(isA<ApiException>()));
    expect(favorites.ids, isEmpty);
  });
}
