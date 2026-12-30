import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/gallery.dart';
import 'package:usta/ui_kit/ui_kit.dart';

void main() {
  for (final scale in [1.0, 1.5]) {
    testWidgets('витрина без ошибок вёрстки, шрифт x$scale', (tester) async {
      tester.view.physicalSize = const Size(360, 6000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      rootBundle.clear();
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      // Не pumpAndSettle: у кнопки loading бесконечная анимация.
      await tester.pumpWidget(const GalleryApp());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('AppColors'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('AppBottomBar + AppButton'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('AppPage'), findsOneWidget);
      expect(find.byTooltip('Назад'), findsOneWidget);
    });
  }

  testWidgets('кнопка не нажимается, пока ждём ответа', (tester) async {
    var taps = 0;
    Widget button({required bool loading}) => MaterialApp(
      home: Center(
        child: AppButton(
          label: 'Отправить',
          loading: loading,
          onPressed: () => taps++,
        ),
      ),
    );

    await tester.pumpWidget(button(loading: true));
    await tester.tap(find.byType(AppButton), warnIfMissed: false);
    expect(taps, 0);

    await tester.pumpWidget(button(loading: false));
    await tester.tap(find.byType(AppButton));
    expect(taps, 1);
  });

  testWidgets('размеры как в макете, в том числе на компьютере', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              AppButton(label: 'Кнопка', onPressed: () {}),
              AppChip(label: 'Чип', selected: true, onTap: () {}),
              const AppSearchField(hint: 'Поиск'),
              const Stack(children: [AppImage('bathroom', height: 100)]),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(AppButton)).height, 52);
    expect(tester.getSize(find.byType(AppChip)).height, 44);
    expect(tester.getSize(find.byType(AppSearchField)).height, 52);
    expect(tester.getSize(find.byType(AppImage)), const Size(800, 100));
    debugDefaultTargetPlatformOverride = null;
  });

  test('у каждой иконки есть файл', () {
    for (final icon in AppIcons.values) {
      expect(File(icon.asset).existsSync(), isTrue, reason: icon.asset);
    }
  });
}
