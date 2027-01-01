import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/photos.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/avatar.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/models/user_role.dart';
import 'package:usta/screens/photo/camera_screen.dart';
import 'package:usta/screens/photo/crop_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/avatar_field.dart';
import 'package:usta/widgets/booking_card.dart';
import 'package:usta/widgets/master_avatar.dart';
import 'package:usta/widgets/review_card.dart';

import 'fake_photos.dart';
import 'fake_server.dart';

void main() {
  late FakeServer server;
  late FakePhotos photos;

  const form = MasterForm(
    trades: {Trade.plumber},
    experience: Experience.from1to3,
    fullName: 'Шерзод Каримов',
    districts: 'Чиланзар',
    priceFrom: 150000,
  );

  setUp(() async {
    photos = FakePhotos.install();
    server = await FakeServer.install();
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openProfile(WidgetTester tester, {MasterForm? form}) async {
    await server.signIn(form: form);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Профиль'));
    expect(find.byType(AvatarField), findsOneWidget);
  }

  /// Из галереи до экрана обрезки.
  Future<void> pick(WidgetTester tester) async {
    photos.photo = await testPhotoBytes(tester);
    await tap(tester, find.byType(AvatarField));
    await tap(tester, find.text('Выбрать из фото'));
    await waitForPhoto(tester);
    await tester.pumpAndSettle();
    expect(find.byType(CropScreen), findsOneWidget);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(CropScreen),
        matching: find.text('Сохранить'),
      ),
    );
    await waitForPhoto(tester);
  }

  test('незнакомая картинка с нового сервера остаётся буквой', () {
    expect(Avatar.parse(null), isNull);
    expect(Avatar.parse('preset/dragon'), isNull);
    expect(Avatar.parse('preset/cat')!.preset, AvatarPreset.cat);
    expect(Avatar.parse('ab12')!.file, 'ab12');
  });

  testWidgets('клиент ставит фото из галереи, меняет и убирает', (
    tester,
  ) async {
    await openProfile(tester);
    expect(find.text('Добавить фото'), findsOneWidget);
    expect(find.textContaining('Его увидят мастера'), findsOneWidget);

    await pick(tester);
    await save(tester);
    expect(find.byType(CropScreen), findsNothing);
    expect(find.text('Фото сохранили'), findsOneWidget);
    expect(session.account!.avatar!.file, FakeServer.photoName(1));
    expect(find.text('Изменить фото'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));

    await tap(tester, find.byType(AvatarField));
    await tap(tester, find.bySemanticsLabel('Готовая картинка 7'));
    expect(session.account!.avatar!.preset, AvatarPreset.cat);
    await tester.pump(const Duration(seconds: 5));

    await tap(tester, find.byType(AvatarField));
    await tap(tester, find.text('Убрать фото'));
    expect(session.account!.avatar, isNull);
    expect(find.text('Добавить фото'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Убирать больше нечего.
    await tap(tester, find.byType(AvatarField));
    expect(find.text('Убрать фото'), findsNothing);
  });

  testWidgets('уходит квадрат, который выбрали', (tester) async {
    await openProfile(tester);
    await pick(tester);
    // Тянем фото вправо: в кадр попадает его левая, красная половина.
    await tester.drag(cropBox, const Offset(600, 0));
    await tester.pumpAndSettle();
    await save(tester);
    final sent = server.photos.single;
    final image = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(sent);
      return (await codec.getNextFrame()).image;
    }))!;
    expect((image.width, image.height), (200, 200));
    final data = (await tester.runAsync(image.toByteData))!;
    Color at(int x) {
      final offset = (100 * image.width + x) * 4;
      return Color.fromARGB(
        255,
        data.getUint8(offset),
        data.getUint8(offset + 1),
        data.getUint8(offset + 2),
      );
    }

    expect(at(5).r, greaterThan(0.7));
    expect(at(190).r, greaterThan(0.7));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('приближают ползунком, колесом и щипком, край не пустой', (
    tester,
  ) async {
    await openProfile(tester);
    await pick(tester);
    AppCrop crop() => tester.widget<AppPhotoCrop>(cropBox).crop;
    const photo = Size(400, 200);
    void isInside() {
      final rect = crop().rect(photo);
      expect(rect.left, greaterThanOrEqualTo(-0.001));
      expect(rect.top, greaterThanOrEqualTo(-0.001));
      expect(rect.right, lessThanOrEqualTo(400.001));
      expect(rect.bottom, lessThanOrEqualTo(200.001));
    }

    expect(crop().zoom, 1);
    await tap(tester, find.byTooltip('Размер: Больше'));
    expect(crop().zoom, closeTo(1.1, 0.001));

    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    final center = tester.getCenter(cropBox);
    mouse.hover(center);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pumpAndSettle();
    expect(crop().zoom, greaterThan(1.5));
    isInside();

    final first = await tester.startGesture(center - const Offset(20, 0));
    final second = await tester.startGesture(center + const Offset(20, 0));
    await first.moveBy(const Offset(-60, 0));
    await second.moveBy(const Offset(60, 0));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(crop().zoom, greaterThan(2));
    isInside();

    await tester.drag(cropBox, const Offset(-3000, 3000));
    await tester.pumpAndSettle();
    isInside();
    // Уменьшили у самого края: за край всё равно не выходим.
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 5000)));
    await tester.pumpAndSettle();
    expect(crop().zoom, 1);
    isInside();
  });

  testWidgets('не сохранилось: кадр остаётся, можно повторить', (tester) async {
    await openProfile(tester);
    await pick(tester);
    server.offline = true;
    await save(tester);
    expect(find.byType(CropScreen), findsOneWidget);
    expect(find.text('Нет связи с сервером'), findsOneWidget);
    server.offline = false;

    server
      ..failWith = 'tooManyPhotos'
      ..failDetails = {'wait': 754};
    await save(tester);
    expect(find.textContaining('Попробуйте через 12:34'), findsOneWidget);

    await save(tester);
    expect(find.byType(CropScreen), findsNothing);
    expect(session.account!.avatar, isNotNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('непонятный файл и отказы объясняем словами', (tester) async {
    await openProfile(tester);
    photos.photo = Uint8List.fromList(List.filled(200, 7));
    await tap(tester, find.byType(AvatarField));
    await tap(tester, find.text('Выбрать из фото'));
    await waitForPhoto(tester);
    expect(find.textContaining('открыть не получилось'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    photos.usesOwnCamera = false;
    for (final (problem, text) in [
      (PhotoProblem.cameraDenied, 'Нет доступа к камере'),
      (PhotoProblem.noCamera, 'Камера не включилась'),
      (PhotoProblem.tooBig, 'Файл слишком большой'),
    ]) {
      photos.problem = problem;
      await tap(tester, find.byType(AvatarField));
      await tap(tester, find.text('Снять на камеру'));
      expect(find.textContaining(text), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    // Передумали: ничего не меняется и не говорится.
    photos
      ..problem = null
      ..photo = null;
    await tap(tester, find.byType(AvatarField));
    await tap(tester, find.text('Выбрать из фото'));
    expect(find.byType(CropScreen), findsNothing);
    expect(session.account!.avatar, isNull);
  });

  testWidgets('на компьютере снимает наша камера и гаснет', (tester) async {
    await openProfile(tester);
    photos
      ..photo = await testPhotoBytes(tester)
      ..problem = PhotoProblem.cameraDenied;
    final closed = FakeCamera.closed;
    await tap(tester, find.byType(AvatarField));
    await tap(tester, find.text('Снять на камеру'));
    expect(find.byType(CameraScreen), findsOneWidget);
    expect(find.text('Нет доступа к камере'), findsOneWidget);

    photos.problem = null;
    await tap(tester, find.text('Повторить'));
    await tap(tester, find.text('Другая камера'));
    await tester.tap(find.text('Сделать снимок'));
    await waitForPhoto(tester);
    await tester.pumpAndSettle();
    expect(find.byType(CropScreen), findsOneWidget);
    expect(FakeCamera.closed, closed + 1);
    await save(tester);
    expect(session.account!.avatar, isNotNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Android закрыл приложение: снимок не потерялся', (tester) async {
    photos.afterRestart = await testPhotoBytes(tester);
    await openProfile(tester);
    await waitForPhoto(tester);
    await tester.pumpAndSettle();
    expect(find.byType(CropScreen), findsOneWidget);
  });

  testWidgets('мастеру подсказываем про лицо, фото сразу в каталоге', (
    tester,
  ) async {
    await openProfile(tester, form: form);
    expect(find.textContaining('С фото лица доверия больше'), findsOneWidget);
    final before = server.requests.where((r) => r == 'GET /masters').length;
    await tap(tester, find.byType(AvatarField));
    await tap(tester, find.bySemanticsLabel('Готовая картинка 2'));
    expect(session.ownMaster!.avatar!.preset, AvatarPreset.wrench);
    final after = server.requests.where((r) => r == 'GET /masters').length;
    expect(after, greaterThan(before));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('клиент, который ещё и мастер, знает, что фото видят все', (
    tester,
  ) async {
    await server.signIn(form: form, role: UserRole.client);
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Профиль'));
    expect(find.textContaining('Вы ещё и мастер'), findsOneWidget);
  });

  testWidgets('видно в каталоге и отзыве', (tester) async {
    server.masters[3]['avatar'] = 'preset/helmet';
    (server.masters[3]['reviews'] as List).first['authorAvatar'] = 'preset/sun';
    await openProfile(tester, form: form);
    await catalog.load();
    expect(catalog.masters![3].avatar!.preset, AvatarPreset.helmet);
    final review = catalog.masters![3].reviews.first;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .localizationsDelegates,
        supportedLocales: tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .supportedLocales,
        locale: const Locale('ru'),
        theme: AppTheme.light,
        home: Scaffold(body: ReviewCard(review: review)),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<MasterAvatar>(find.byType(MasterAvatar)).avatar!.preset,
      AvatarPreset.sun,
    );
  });

  testWidgets('мастер видит фото клиента ещё до ответа на заявку', (
    tester,
  ) async {
    await server.signIn(form: form);
    server.addBooking(toMe: true, body: {'clientAvatar': 'preset/bird'});
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Записи'));
    final avatar = tester.widget<MasterAvatar>(
      find.descendant(
        of: find.byType(BookingCard),
        matching: find.byType(MasterAvatar),
      ),
    );
    expect(avatar.avatar!.preset, AvatarPreset.bird);
  });
}
