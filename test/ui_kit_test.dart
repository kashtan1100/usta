import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/gallery.dart';
import 'package:usta/l10n/translations.dart';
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

      await tester.tap(find.text('Тёмная тема'));
      await tester.pump();
      expect(
        Theme.of(tester.element(find.text('AppColors'))).brightness,
        Brightness.dark,
      );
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
      theme: AppTheme.light,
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

  testWidgets('сумма: разряды, курсор, только цифры', (tester) async {
    int? value;
    rootBundle.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          Translations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        locale: const Locale('ru'),
        supportedLocales: Translations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => AppAmountField(
              label: 'Сумма',
              value: value,
              onChanged: (next) => setState(() => value = next),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    TextEditingValue shown() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.value;
    String plain() => shown().text.replaceAll(RegExp(r'\s'), ' ');

    await tester.enterText(find.byType(TextField), '1500000');
    expect(plain(), '1 500 000');
    expect(value, 1500000);

    // Вставили 2 после первой цифры: курсор остаётся за ней.
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '12 500 000',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await tester.pump();
    expect(plain(), '12 500 000');
    expect(shown().selection.baseOffset, 2);

    await tester.enterText(find.byType(TextField), 'abc');
    expect(value, isNull);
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
              const AppSearchField(hint: 'Поиск', compact: true),
              AppSearchButton(hint: 'Поиск', onTap: () {}),
              const Stack(children: [AppImage('bathroom', height: 100)]),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(AppButton)).height, 52);
    expect(tester.getSize(find.byType(AppChip)).height, 44);
    expect(tester.getSize(find.byType(AppSearchField).first).height, 52);
    expect(tester.getSize(find.byType(AppSearchField).last).height, 44);
    expect(tester.getSize(find.byType(AppSearchButton)).height, 52);
    expect(tester.getSize(find.byType(AppImage)), const Size(800, 100));
    debugDefaultTargetPlatformOverride = null;
  });

  test('у каждой иконки есть файл', () {
    for (final icon in AppIcons.values) {
      expect(File(icon.asset).existsSync(), isTrue, reason: icon.asset);
    }
  });
}
