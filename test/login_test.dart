import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/user_role.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/login/code_screen.dart';
import 'package:usta/screens/login/phone_screen.dart';
import 'package:usta/screens/master_form/master_form_screen.dart';
import 'package:usta/screens/new_work/new_work_screen.dart';
import 'package:usta/screens/profile/profile_screen.dart';
import 'package:usta/screens/role/role_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

void main() {
  setUp(session.signOut);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text, {int field = 0}) async {
    await tester.enterText(find.byType(TextField).at(field), text);
    await tester.pumpAndSettle();
  }

  String shown(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).controller.text;

  AppButton button(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(AppButton, label));

  Future<void> openRole(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    await tap(tester, find.text('Профиль'));
    expect(find.byType(RoleScreen), findsOneWidget);
  }

  Future<void> openPhone(WidgetTester tester) async {
    await openRole(tester);
    await tap(tester, find.text('Я мастер'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(PhoneScreen), findsOneWidget);
  }

  Future<void> openCode(WidgetTester tester) async {
    await openPhone(tester);
    await type(tester, '901234567');
    await tap(tester, find.text('Получить код'));
    expect(find.byType(CodeScreen), findsOneWidget);
  }

  testWidgets('клиент возвращается на главную без входа', (tester) async {
    await openRole(tester);
    await tap(tester, find.text('Я клиент'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(RoleScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(session.role, UserRole.client);
    expect(session.isSignedIn, isFalse);
  });

  testWidgets('из выбора роли можно выйти, ничего не выбрав', (tester) async {
    await openRole(tester);
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(session.role, isNull);
  });

  testWidgets('мастер: номер, код, анкета, новая работа, кабинет', (
    tester,
  ) async {
    await openCode(tester);
    expect(find.text('Отправили на +998 90 123 45 67'), findsOneWidget);
    expect(session.isSignedIn, isFalse);

    await type(tester, '4817');
    expect(find.byType(MasterFormScreen), findsOneWidget);
    expect(session.phone, '901234567');
    expect(session.role, UserRole.master);

    const next = 'Дальше: добавить работы';
    expect(button(tester, next).onPressed, isNull);
    await tap(tester, find.text('Сантехник'));
    await tap(tester, find.text('Плитка'));
    await tap(tester, find.text('Мебель'));
    await tap(tester, find.text('Мебель'));
    await tap(tester, find.text('9 и больше'));
    await type(tester, 'Шерзод Каримов');
    await type(tester, 'Чиланзар, Юнусабад', field: 1);
    expect(button(tester, next).onPressed, isNull);
    await type(tester, '150000', field: 2);

    await tap(tester, find.text(next));
    expect(find.byType(MasterFormScreen), findsNothing);
    expect(find.byType(NewWorkScreen), findsOneWidget);
    final form = session.masterForm;
    expect(form.trades, {Trade.plumber, Trade.tiling});
    expect(form.experience, Experience.over9);
    expect(form.priceFrom, 150000);

    // Работу можно добавить потом: «Назад» ведёт в кабинет.
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(ProfileScreen), findsOneWidget);
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(HomeScreen), findsOneWidget);

    // Анкета заполнена: из меню сразу в кабинет.
    await tap(tester, find.text('Профиль'));
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('после входа «Назад» из анкеты ведёт на главную', (tester) async {
    await openCode(tester);
    await type(tester, '4817');
    await tap(tester, find.text('Электрик'));
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(CodeScreen), findsNothing);
    expect(session.masterForm.trades, {Trade.electrician});

    // Анкета не закончена: номер второй раз не спрашиваем, ответы на месте.
    await tap(tester, find.text('Профиль'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(MasterFormScreen), findsOneWidget);
    expect(
      tester.widget<AppChip>(find.widgetWithText(AppChip, 'Электрик')).selected,
      isTrue,
    );
  });

  testWidgets('номер: формат, вставка и проверка', (tester) async {
    await openPhone(tester);
    const pasted = {
      '901234567': '90 123 45 67',
      '+998 90 123-45-67': '90 123 45 67',
      '998901234567': '90 123 45 67',
      '+99890': '90',
      // Начинается на 998, но это сам номер, а не код страны.
      '998123456': '99 812 34 56',
      'abc': '',
      '90123': '90 123',
    };
    for (final MapEntry(key: text, value: expected) in pasted.entries) {
      await type(tester, text);
      expect(shown(tester), expected, reason: text);
    }

    const error = 'Введите номер целиком: 9 цифр после +998';
    await tap(tester, find.text('Получить код'));
    expect(find.byType(CodeScreen), findsNothing);
    expect(find.text(error), findsOneWidget);

    await type(tester, '9012345');
    expect(find.text(error), findsNothing);
    await type(tester, '901234567');
    // Лишняя цифра не помещается.
    await type(tester, '90 123 45 678');
    expect(shown(tester), '90 123 45 67');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(CodeScreen), findsOneWidget);
  });

  testWidgets('код: набор, удаление, вставка, ошибка', (tester) async {
    await openCode(tester);
    // Курсор уже в поле.
    expect(tester.testTextInput.isVisible, isTrue);
    expect(button(tester, 'Войти').onPressed, isNull);

    await type(tester, '48');
    expect(find.text('4'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    expect(shown(tester), '4');

    await type(tester, '0000');
    expect(find.textContaining('Код не подошёл'), findsOneWidget);
    expect(find.byType(CodeScreen), findsOneWidget);
    expect(shown(tester), isEmpty);
    expect(session.isSignedIn, isFalse);
    // Можно сразу набирать снова.
    expect(tester.testTextInput.isVisible, isTrue);

    await type(tester, '12');
    expect(find.textContaining('Код не подошёл'), findsNothing);
    // Вставили что-то длинное, это не код.
    await type(tester, '12901234567');
    expect(shown(tester), '12');
    // Код вставили целиком после двух набранных цифр.
    await type(tester, '1248 17');
    expect(find.byType(MasterFormScreen), findsOneWidget);
  });

  testWidgets('новый код только через минуту', (tester) async {
    await openCode(tester);
    const resend = 'Отправить код ещё раз';
    expect(find.text(resend), findsNothing);
    await tester.pump(const Duration(seconds: 18));
    expect(find.text('Новый код можно запросить через 0:42'), findsOneWidget);
    await tester.pump(const Duration(seconds: 42));
    expect(find.textContaining('Новый код'), findsNothing);
    await tap(tester, find.text(resend));
    expect(find.text(resend), findsNothing);
    expect(find.textContaining('Новый код'), findsOneWidget);
  });

  testWidgets('кнопку не закрывает клавиатура', (tester) async {
    await openPhone(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();
    final bottom = tester.getBottomLeft(find.byType(AppButton)).dy;
    expect(bottom, lessThanOrEqualTo(844 - 336));
  });
}
