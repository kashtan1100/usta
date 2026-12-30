import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/user_role.dart';
import 'package:usta/models/work.dart';
import 'package:usta/screens/account/account_screen.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/new_work/new_work_screen.dart';
import 'package:usta/screens/profile/profile_screen.dart';
import 'package:usta/screens/role/role_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/master_card.dart';

import 'fake_server.dart';

void main() {
  const work = Work(
    title: 'Душевая',
    category: 'Ванные',
    image: 'shower',
    term: Duration(days: 5),
    price: 9000000,
    done: [],
  );

  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
    await server.signIn(
      form: const MasterForm(
        trades: {Trade.plumber},
        experience: Experience.from1to3,
        fullName: 'Шерзод Каримов',
        districts: 'Чиланзар',
        priceFrom: 150000,
      ),
    );
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(AppTextField, label),
    matching: find.byType(TextField),
  );

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(field(label), text);
    await tester.pumpAndSettle();
  }

  Finder inCard(String text) =>
      find.descendant(of: find.byType(MasterCard), matching: find.text(text));

  Future<void> openProfile(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Профиль'));
    expect(find.byType(ProfileScreen), findsOneWidget);
  }

  Future<void> pickPhoto(WidgetTester tester, String slot) async {
    await tap(tester, find.text(slot));
    await tap(tester, find.bySemanticsLabel('Фото 2'));
  }

  testWidgets('у клиента свой профиль', (tester) async {
    await session.setRole(UserRole.client);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Профиль'));
    expect(find.byType(AccountScreen), findsOneWidget);
  });

  testWidgets('новый мастер: без рейтинга и выдуманных чисел', (tester) async {
    await openProfile(tester);
    expect(inCard('Шерзод Каримов'), findsOneWidget);
    expect(inCard('Сантехник, Чиланзар'), findsOneWidget);
    expect(find.byType(AppRating), findsNothing);
    expect(find.textContaining('отзыв'), findsNothing);
    expect(find.textContaining('0 работ'), findsNothing);
    expect(find.textContaining('Добавьте первую работу'), findsOneWidget);

    // Пока нет работ, в каталоге его нет.
    await tap(tester, find.byTooltip('Назад'));
    expect(find.text('Шерзод Каримов'), findsNothing);
  });

  testWidgets('профиль: сохраняется по кнопке', (tester) async {
    await openProfile(tester);
    await type(tester, 'Имя и фамилия', 'Шерзод Алиев');
    await type(tester, 'Район', 'Юнусабад');
    await type(tester, 'Цена от, сум', '200000');
    await tap(tester, find.byType(AppSelectField));
    await tap(tester, find.widgetWithText(AppChip, 'Плитка'));
    expect(session.masterForm.fullName, 'Шерзод Каримов');
    expect(inCard('Сантехник, Чиланзар'), findsOneWidget);

    await tap(tester, find.text('Сохранить'));
    expect(find.text('Изменения сохранены'), findsOneWidget);
    expect(inCard('Шерзод Алиев'), findsOneWidget);
    expect(inCard('Сантехник, Плитка, Юнусабад'), findsOneWidget);
    expect(session.masterForm.priceFrom, 200000);

    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Профиль'));
    expect(
      tester.widget<TextField>(field('Имя и фамилия')).controller!.text,
      'Шерзод Алиев',
    );
  });

  testWidgets('профиль: пустые поля не сохраняются', (tester) async {
    await openProfile(tester);
    await type(tester, 'Имя и фамилия', '  ');
    await type(tester, 'Район', '');
    await type(tester, 'Цена от, сум', '0');
    await tap(tester, find.byType(AppSelectField));
    await tap(tester, find.widgetWithText(AppChip, 'Сантехник'));
    for (final error in [
      'Напишите имя',
      'Напишите район',
      'Укажите цену',
      'Выберите хотя бы одну профессию',
    ]) {
      expect(find.text(error), findsOneWidget);
    }
    await tap(tester, find.text('Сохранить'));
    expect(find.text('Изменения сохранены'), findsNothing);
    expect(session.masterForm.fullName, 'Шерзод Каримов');
    expect(session.masterForm.trades, {Trade.plumber});
  });

  testWidgets('работа: проверка полей', (tester) async {
    await openProfile(tester);
    await tap(tester, find.text('Добавить'));
    const errors = [
      'Добавьте фото «После»',
      'Напишите название',
      'Напишите название коллекции',
      'Укажите стоимость',
      'Укажите срок',
    ];
    for (final error in errors) {
      expect(find.text(error), findsNothing);
    }
    await tap(tester, find.text('Выложить работу'));
    for (final error in errors) {
      expect(find.text(error), findsOneWidget);
    }
    expect(session.works, isEmpty);

    await pickPhoto(tester, 'После');
    await type(tester, 'Название', 'Ванная');
    await type(tester, 'Название коллекции', 'Ванные');
    await type(tester, 'Стоимость, сум', '18000000');
    await type(tester, 'Срок', '30');
    for (final error in errors) {
      expect(find.text(error), findsNothing);
    }

    // 30 часов показались бы как «1 день».
    await tap(tester, find.text('дней'));
    await tap(tester, find.text('часов'));
    expect(find.text('Больше суток указывайте в днях'), findsOneWidget);
    await tap(tester, find.text('Выложить работу'));
    expect(session.works, isEmpty);

    await tap(tester, find.byTooltip('Убрать фото'));
    expect(find.text('Добавьте фото «После»'), findsOneWidget);
  });

  testWidgets('работа: выложить, открыть, найти в каталоге', (tester) async {
    await openProfile(tester);
    // Несохранённая правка не пропадает, пока добавляют работу.
    await type(tester, 'Имя и фамилия', 'Шерзод Алиев');
    await tap(tester, find.text('Добавить'));
    expect(find.byType(NewWorkScreen), findsOneWidget);

    await pickPhoto(tester, 'До');
    await pickPhoto(tester, 'После');
    await pickPhoto(tester, 'Добавить ещё фото');
    await type(tester, 'Название', 'Ванная под ключ');
    await type(tester, 'Название коллекции', 'Ванные');
    await type(tester, 'Стоимость, сум', '18000000');
    await type(tester, 'Срок', '3');
    await tap(tester, find.text('дня'));
    await tap(tester, find.text('часа'));
    await type(tester, 'Что сделано', 'Снял плитку\n\n Заменил трубы ');
    await tap(tester, find.text('Выложить работу'));

    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Работа выложена'), findsOneWidget);
    expect(
      tester.widget<TextField>(field('Имя и фамилия')).controller!.text,
      'Шерзод Алиев',
    );
    expect(inCard('1 работа'), findsOneWidget);
    expect(find.textContaining('Добавьте первую работу'), findsNothing);

    await tap(tester, find.byType(AppImageButton));
    expect(find.byType(WorkScreen), findsOneWidget);
    for (final text in [
      'Ванная под ключ',
      '18 млн сум',
      '3 часа',
      'Снял плитку',
      'Заменил трубы',
      'До',
      'После',
      'Фото',
    ]) {
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data?.replaceAll(RegExp('[\u00A0\u202F]'), ' ') == text,
        ),
        findsOneWidget,
        reason: text,
      );
    }

    tester
        .state<NavigatorState>(find.byType(Navigator))
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Шерзод Каримов'), findsOneWidget);
    await tap(tester, find.text('Что нужно сделать?'));
    await tester.enterText(find.byType(TextField), 'шерзод');
    await tester.pumpAndSettle();
    expect(find.text('Мастера, 1'), findsOneWidget);
  });

  testWidgets('работа: коллекция из существующих', (tester) async {
    await session.publishWork(work);
    await openProfile(tester);
    await tap(tester, find.text('Добавить'));
    // Последняя коллекция уже выбрана, название не спрашиваем.
    expect(find.text('Название коллекции'), findsNothing);
    await pickPhoto(tester, 'После');
    await type(tester, 'Название', 'Ванная');
    await type(tester, 'Стоимость, сум', '100000');
    await type(tester, 'Срок', '1');

    // То же название, набранное заново, второй коллекции не создаёт.
    await tap(tester, find.text('Новая'));
    await type(tester, 'Название коллекции', ' ванные ');
    await tap(tester, find.text('Выложить работу'));
    expect(session.works.map((work) => work.category), ['Ванные', 'Ванные']);
    final collection = session.ownMaster!.collections.single;
    expect(collection.worksCount, 2);
    expect(collection.images.length, 2);
  });

  testWidgets('смена роли: клиент и обратно, работы на месте', (tester) async {
    await session.publishWork(work);
    await openProfile(tester);

    // Передумали: возвращаемся в тот же кабинет.
    await tap(tester, find.text('Сменить роль'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(ProfileScreen), findsOneWidget);

    await tap(tester, find.text('Сменить роль'));
    await tap(tester, find.text('Я клиент'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(ProfileScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(session.role, UserRole.client);

    await tap(tester, find.text('Профиль'));
    expect(find.byType(AccountScreen), findsOneWidget);
    await tap(tester, find.text('Сменить роль'));
    await tap(tester, find.text('Я мастер'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(session.works.single.title, work.title);
  });

  testWidgets('выход: спрашивает и возвращает к выбору роли', (tester) async {
    await session.publishWork(work);
    await openProfile(tester);

    await tap(tester, find.text('Выйти'));
    await tap(tester, find.text('Отмена'));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(session.isSignedIn, isTrue);

    await tap(tester, find.text('Выйти'));
    await tap(tester, find.widgetWithText(AppButton, 'Выйти').last);
    expect(find.byType(ProfileScreen), findsNothing);
    expect(find.byType(RoleScreen), findsOneWidget);
    expect(find.text('Вы вышли из аккаунта'), findsOneWidget);
    expect(session.isSignedIn, isFalse);
    expect(session.works, isEmpty);
    expect(server.requests, contains('POST /auth/signout'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Работы остались на сервере: в каталоге мастера по-прежнему видно.
    await tap(tester, find.text('Я клиент'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Шерзод Каримов'), findsOneWidget);
  });

  testWidgets('нет связи: правки и работа не пропадают', (tester) async {
    await openProfile(tester);
    server.offline = true;
    await type(tester, 'Имя и фамилия', 'Шерзод Алиев');
    await tap(tester, find.text('Сохранить'));
    expect(find.text('Нет связи с сервером'), findsOneWidget);
    expect(inCard('Шерзод Каримов'), findsOneWidget);
    expect(find.text('Шерзод Алиев'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tap(tester, find.text('Сменить роль'));
    await tap(tester, find.text('Я клиент'));
    await tap(tester, find.text('Продолжить'));
    expect(find.byType(RoleScreen), findsOneWidget);
    expect(session.role, UserRole.master);
    await tap(tester, find.byTooltip('Назад'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tap(tester, find.text('Добавить'));
    await pickPhoto(tester, 'После');
    await type(tester, 'Название', 'Ванная');
    await type(tester, 'Название коллекции', 'Ванные');
    await type(tester, 'Стоимость, сум', '100000');
    await type(tester, 'Срок', '1');
    await tap(tester, find.text('Выложить работу'));
    expect(find.byType(NewWorkScreen), findsOneWidget);
    expect(session.works, isEmpty);
    server.offline = false;
    await tap(tester, find.text('Выложить работу'));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(session.works.single.title, 'Ванная');
  });
}
