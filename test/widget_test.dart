import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/screens/master/master_screen.dart';

void main() {
  Future<void> openApp(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    // Кэш ассетов не переживает смену теста.
    rootBundle.clear();
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  testWidgets('на главной все мастера', (tester) async {
    await openApp(tester);
    for (final name in ['Алишер', 'Бахтиёр', 'Дильшод', 'Жасур']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Мастера рядом'), findsOneWidget);
  });

  testWidgets('поиск по профессии', (tester) async {
    await openApp(tester);
    await tester.enterText(find.byType(TextField), 'ЭЛЕКТ');
    await tester.pumpAndSettle();
    expect(find.text('Бахтиёр'), findsOneWidget);
    expect(find.text('Алишер'), findsNothing);
    expect(find.text('Мастера, 1'), findsOneWidget);

    // Прежнее название профессии тоже находится.
    await tester.enterText(find.byType(TextField), 'плиточник');
    await tester.pumpAndSettle();
    expect(find.text('Дильшод'), findsOneWidget);
    expect(find.text('Бахтиёр'), findsNothing);
  });

  testWidgets('плитка профессии фильтрует, «Все» сбрасывает', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Сантехник'));
    await tester.pumpAndSettle();
    expect(find.text('Жасур'), findsOneWidget);
    expect(find.text('Дильшод'), findsNothing);

    await tester.tap(find.text('Все'));
    await tester.pumpAndSettle();
    expect(find.text('Дильшод'), findsOneWidget);
  });

  testWidgets('переход к мастеру, фильтр работ и возврат', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Алишер'));
    await tester.pumpAndSettle();
    expect(find.byType(MasterScreen), findsOneWidget);
    expect(find.text('126 отзывов'), findsOneWidget);
    expect(find.text('9 лет'), findsOneWidget);

    await tester.tap(find.text('Кухни'));
    await tester.pumpAndSettle();
    expect(find.text('Мойка и смеситель'), findsOneWidget);
    expect(find.text('Душ без поддона'), findsNothing);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.byType(MasterScreen), findsNothing);
  });

  testWidgets('крупный системный шрифт не ломает вёрстку', (tester) async {
    await openApp(tester, textScale: 1.5);
    await tester.tap(find.text('Алишер'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
