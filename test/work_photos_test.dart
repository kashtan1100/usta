import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/l10n/translations.dart';
import 'package:usta/models/work.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

void main() {
  setUp(FakeServer.install);

  Future<void> open(
    WidgetTester tester,
    Size size, {
    List<String> more = const ['sink', 'shower', 'bathroom'],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: [
          Translations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        locale: const Locale('ru'),
        supportedLocales: Translations.supportedLocales,
        home: WorkScreen(
          master: testMasters.first,
          work: Work(
            title: 'Кран',
            category: 'Одна такая',
            image: 'sink',
            before: 'before',
            morePhotos: more,
            term: const Duration(days: 2),
            price: 1000000,
            done: const ['Поставил кран'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('телефон: листаем пальцем, первым «до» и «после»', (
    tester,
  ) async {
    await open(tester, const Size(390, 844));
    expect(find.text('1 / 4'), findsOneWidget);
    expect(find.text('До'), findsOneWidget);
    expect(find.text('После'), findsOneWidget);
    expect(find.byTooltip('Следующее фото'), findsNothing);
    await tester.drag(find.byType(AppGallery), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 4'), findsOneWidget);
    expect(find.text('До'), findsNothing);
    // Вверх и вниз страница по-прежнему прокручивается с самого фото.
    await tester.drag(find.byType(AppGallery), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(AppGallery)).dy, lessThan(0));
  });

  testWidgets('компьютер: стрелки, на краях их нет', (tester) async {
    await open(tester, const Size(1440, 900));
    final next = find.byTooltip('Следующее фото');
    final previous = find.byTooltip('Предыдущее фото');
    expect(previous, findsNothing);
    for (final text in ['2 / 4', '3 / 4', '4 / 4']) {
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
    expect(next, findsNothing);
    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(find.text('3 / 4'), findsOneWidget);

    // Мышью тоже можно потянуть.
    await tester.drag(
      find.byType(AppGallery),
      const Offset(500, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('2 / 4'), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();

    // Окно сузили: фото то же.
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('3 / 4'), findsOneWidget);
  });

  testWidgets('маленькое фото открывается вверху', (tester) async {
    await open(tester, const Size(390, 844));
    final last = find.byType(AppImageButton).at(2);
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(find.text('4 / 4'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(AppGallery)).dy, 0);
  });

  testWidgets('листать нечего: ни стрелок, ни счётчика', (tester) async {
    await open(tester, const Size(1440, 900), more: const []);
    expect(find.text('После'), findsOneWidget);
    expect(find.byTooltip('Следующее фото'), findsNothing);
    expect(find.text('1 / 1'), findsNothing);
  });
}
