import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/screens/filters/filters_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/search/search_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

void main() {
  setUp(FakeServer.install);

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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openSearch(WidgetTester tester) async {
    await openApp(tester);
    await tap(tester, find.text('Что нужно сделать?'));
    expect(find.byType(SearchScreen), findsOneWidget);
  }

  testWidgets('на главной все мастера', (tester) async {
    await openApp(tester);
    for (final name in ['Алишер', 'Бахтиёр', 'Дильшод', 'Жасур']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Мастера рядом'), findsOneWidget);
  });

  testWidgets('поиск по профессии', (tester) async {
    await openSearch(tester);
    // Курсор уже в поле.
    expect(tester.testTextInput.isVisible, isTrue);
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

  testWidgets('плитка профессии открывает поиск с фильтром, «Все» без него', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('Сантехник'));
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.text('Мастера, 2'), findsOneWidget);
    expect(find.text('Жасур'), findsOneWidget);
    expect(find.text('Дильшод'), findsNothing);

    // Крестик на чипе убирает фильтр.
    await tap(tester, find.widgetWithText(AppFilterChip, 'Сантехник'));
    expect(find.byType(AppFilterChip), findsNothing);
    expect(find.text('Дильшод'), findsOneWidget);

    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Все'));
    expect(find.text('Мастера, 4'), findsOneWidget);
    expect(find.byType(AppFilterChip), findsNothing);
  });

  testWidgets('поиск по работам, вкладка «Работы» и пустой результат', (
    tester,
  ) async {
    await openSearch(tester);
    await tester.enterText(find.byType(TextField), 'ванная под ключ');
    await tester.pumpAndSettle();
    expect(find.text('Мастера, 1'), findsOneWidget);
    expect(find.text('1 похожая работа'), findsOneWidget);

    await tap(tester, find.text('Работы, 1'));
    await tap(tester, find.text('Ванная под ключ'));
    expect(find.byType(WorkScreen), findsOneWidget);
    await tap(tester, find.byTooltip('Назад'));

    await tester.enterText(find.byType(TextField), 'вертолёт');
    await tester.pumpAndSettle();
    expect(find.text('Ничего не нашли'), findsOneWidget);
  });

  testWidgets('фильтры меняют результаты, сброс возвращает всё', (
    tester,
  ) async {
    await openSearch(tester);
    await tap(tester, find.byTooltip('Фильтры'));
    expect(find.text('Показать 4'), findsOneWidget);

    await tap(tester, find.text('От 4,5'));
    expect(find.text('Показать 3'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '150000');
    await tester.pumpAndSettle();
    expect(find.text('Показать 2'), findsOneWidget);
    await tap(tester, find.text('Чиланзар'));
    await tap(tester, find.text('Показать 1'));

    expect(find.byType(FiltersScreen), findsNothing);
    expect(find.text('Алишер'), findsOneWidget);
    expect(find.text('Бахтиёр'), findsNothing);
    expect(find.byType(AppFilterChip), findsNWidgets(3));
    await tap(tester, find.widgetWithText(AppFilterChip, 'Чиланзар'));
    expect(find.text('Бахтиёр'), findsOneWidget);

    // Сбросили, но вышли «Назад»: прежние фильтры на месте.
    await tap(tester, find.byTooltip('Фильтры'));
    await tap(tester, find.text('Сбросить'));
    expect(find.text('Показать 4'), findsOneWidget);
    final max = tester.widget<TextField>(find.byType(TextField).last);
    expect(max.controller!.text, isEmpty);
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(AppFilterChip), findsNWidgets(2));

    await tap(tester, find.byTooltip('Фильтры'));
    await tap(tester, find.text('Сбросить'));
    await tap(tester, find.text('Показать 4'));
    expect(find.byType(AppFilterChip), findsNothing);
    expect(find.text('Мастера, 4'), findsOneWidget);
  });

  testWidgets('в фильтрах «Ещё» показывает остальные профессии', (
    tester,
  ) async {
    await openSearch(tester);
    await tap(tester, find.byTooltip('Фильтры'));
    expect(find.text('Электрик'), findsNothing);
    await tap(tester, find.text('Ещё'));
    await tap(tester, find.text('Электрик'));
    await tap(tester, find.text('Показать 1'));
    expect(find.text('Бахтиёр'), findsOneWidget);
  });

  testWidgets('работа: до и после, соседние работы, мастер', (tester) async {
    await openApp(tester);
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.text('Ванная под ключ'));
    expect(find.text('До'), findsOneWidget);
    expect(find.text('После'), findsOneWidget);
    expect(find.text('Положил плитку 20×20, бирюза'), findsOneWidget);
    expect(find.text('Ещё из коллекции «Ванные»'), findsOneWidget);

    // У этой работы нет фото «До».
    await tap(tester, find.text('Раковина и тумба'));
    expect(find.text('Повесил зеркало'), findsOneWidget);
    expect(find.text('До'), findsNothing);

    await tap(tester, find.text('Сантехник, 5 работ'));
    expect(find.byType(MasterScreen), findsOneWidget);
  });

  testWidgets('переход к мастеру, фильтр работ и возврат', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Алишер'));
    await tester.pumpAndSettle();
    expect(find.byType(MasterScreen), findsOneWidget);
    // В шапке и в блоке «Рейтинг».
    expect(find.text('126 отзывов'), findsNWidgets(2));
    expect(find.text('9 и больше'), findsOneWidget);

    await tester.tap(find.widgetWithText(AppChip, 'Кухни'));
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
