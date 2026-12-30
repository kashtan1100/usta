import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/screens/filters/filters_screen.dart';
import 'package:usta/data/session.dart';
import 'package:usta/screens/login/code_screen.dart';
import 'package:usta/screens/login/phone_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/master_form/master_form_screen.dart';
import 'package:usta/screens/role/role_screen.dart';
import 'package:usta/screens/search/search_screen.dart';
import 'package:usta/screens/work/work_screen.dart';

/// Открывает экраны на разных размерах. Если что-то не поместилось,
/// Flutter сообщает об ошибке, и тест падает.
void main() {
  const screens = {
    'маленький телефон': (Size(320, 568), EdgeInsets.zero),
    'Android': (Size(412, 915), EdgeInsets.only(top: 24, bottom: 24)),
    'iPhone': (Size(393, 852), EdgeInsets.only(top: 59, bottom: 34)),
    'iPhone на боку': (
      Size(852, 393),
      EdgeInsets.only(left: 59, right: 59, bottom: 21),
    ),
    'планшет': (Size(768, 1024), EdgeInsets.only(top: 24, bottom: 20)),
    'ноутбук': (Size(1280, 720), EdgeInsets.zero),
    'большой монитор': (Size(1920, 1080), EdgeInsets.zero),
  };

  screens.forEach((name, screen) {
    for (final textScale in [1.0, 1.5]) {
      testWidgets('$name, шрифт x$textScale', (tester) async {
        final (size, insets) = screen;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.view.padding = FakeViewPadding(
          left: insets.left,
          top: insets.top,
          right: insets.right,
          bottom: insets.bottom,
        );
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        rootBundle.clear();
        session.signOut();

        await tester.pumpWidget(const UstaApp());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Меню слева только на компьютере.
        final menu = tester.getCenter(find.text('Профиль'));
        expect(menu.dx < 100, size.width >= 1000);

        Future<void> open(Finder finder, Type screen) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
          expect(find.byType(screen), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        await open(find.text('Алишер'), MasterScreen);
        expect(find.text('Позвать мастера'), findsOneWidget);

        await open(find.text('Ванная под ключ'), WorkScreen);
        expect(find.text('Хочу так же'), findsOneWidget);

        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
        await open(find.text('Сантехник'), SearchScreen);
        await open(find.byTooltip('Фильтры'), FiltersScreen);
        await open(find.text('Есть фото до и после'), FiltersScreen);
        await open(find.textContaining('Показать'), SearchScreen);
        await open(find.textContaining('Работы,'), SearchScreen);
        expect(find.text('Ванная под ключ'), findsOneWidget);

        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
        await open(find.text('Профиль'), RoleScreen);
        await open(find.text('Продолжить'), PhoneScreen);
        await open(find.text('Получить код'), PhoneScreen);
        expect(find.textContaining('Введите номер'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '901234567');
        await open(find.text('Получить код'), CodeScreen);
        await tester.enterText(find.byType(TextField), '0000');
        await tester.pump(const Duration(minutes: 1));
        await open(find.text('Отправить код ещё раз'), CodeScreen);
        await tester.enterText(find.byType(TextField), '4817');
        await tester.pumpAndSettle();
        await open(find.text('Другое'), MasterFormScreen);
      });
    }
  });
}
