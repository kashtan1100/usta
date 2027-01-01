import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/camera.dart';
import 'package:usta/data/photos.dart';
import 'package:usta/screens/account/account_screen.dart';
import 'package:usta/screens/photo/camera_screen.dart';
import 'package:usta/screens/photo/crop_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/avatar_field.dart';
import 'package:usta/widgets/call_host.dart';

import 'fake_server.dart';

/// Камера и галерея без устройства.
class FakePhotos implements PhotoSource {
  /// Что «выбрал» человек. null: передумал.
  Uint8List? photo;

  /// Чем отвечает устройство вместо фото.
  PhotoProblem? problem;

  /// Снимок, который Android вернул после перезапуска приложения.
  Uint8List? afterRestart;

  @override
  bool usesOwnCamera = true;

  Future<Uint8List?> _take() async {
    if (problem case final problem?) throw PhotoException(problem);
    return photo;
  }

  @override
  Future<Uint8List?> pick() => _take();

  @override
  Future<Uint8List?> shoot({bool isSelfie = true}) => _take();

  @override
  Future<Uint8List?> lost() async {
    final bytes = afterRestart;
    afterRestart = null;
    return bytes;
  }

  /// Подключает к приложению вместе с камерой компьютера.
  static FakePhotos install() {
    final photos = photoSource = FakePhotos();
    createCamera = () => FakeCamera(photos);
    photoImage = (file, {isLarge = false}) => MemoryImage(_dot);
    supportImage = photoImage;
    return photos;
  }
}

class FakeCamera implements PhotoCamera {
  FakeCamera(this._photos);

  final FakePhotos _photos;
  static int opened = 0;
  static int closed = 0;

  @override
  bool get hasOther => true;

  @override
  Size get size => const Size(640, 480);

  @override
  Future<void> open() async {
    if (_photos.problem case final problem?) throw PhotoException(problem);
    opened++;
  }

  @override
  Future<void> next() => open();

  @override
  Widget preview() => const ColoredBox(color: Colors.grey);

  @override
  Future<Uint8List> shoot() async => _photos.photo!;

  @override
  Future<void> close() async => closed++;
}

/// Картинка: левая половина красная, правая синяя.
Future<ui.Image> testPhoto(WidgetTester tester, int width, int height) async =>
    (await tester.runAsync(() {
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..drawRect(
          Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
          Paint()..color = const Color(0xFFDC1414),
        )
        ..drawRect(
          Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
          Paint()..color = const Color(0xFF1414DC),
        );
      return recorder.endRecording().toImage(width, height);
    }))!;

Future<Uint8List> testPhotoBytes(
  WidgetTester tester, [
  int width = 400,
  int height = 200,
]) async {
  final image = await testPhoto(tester, width, height);
  final data = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Картинки открываются не в тестовом времени, их надо подождать.
Future<void> waitForPhoto(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Прозрачная точка, самый маленький PNG.
final _dot = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x0D, 0x49, //
  0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 0x1F, 0x15, //
  0xC4, 0x89, 0, 0, 0, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, //
  0, 1, 0, 0, 5, 0, 1, 0x0D, 0x0A, 0x2D, 0xB4, 0, 0, 0, 0, 0x49, 0x45, //
  0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Место, где двигают фото.
final cropBox = find.byType(AppPhotoCrop);

/// Открывает всё, что связано с фото: выбор, камеру с отказами и обрезку
/// с ошибкой. Вошедший должен быть клиентом.
Future<void> checkPhotoScreens(WidgetTester tester, FakeServer server) async {
  final photos = FakePhotos.install();
  void fits(String reason) =>
      expect(tester.takeException(), isNull, reason: reason);

  server.me!['avatar'] = 'preset/cat';
  await tester.pumpWidget(const UstaApp());
  await tester.pumpAndSettle();
  final navigator = appNavigator.currentState!;
  void open(Widget screen) =>
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));

  open(const AccountScreen());
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byType(AvatarField));
  await tester.tap(find.byType(AvatarField));
  await tester.pumpAndSettle();
  fits('выбор');
  navigator.pop();
  await tester.pumpAndSettle();

  for (final problem in [null, ...PhotoProblem.values.take(2)]) {
    photos.problem = problem;
    open(const CameraScreen());
    await tester.pumpAndSettle();
    fits('камера $problem');
    navigator.pop();
    await tester.pumpAndSettle();
  }

  final photo = await testPhoto(tester, 300, 500);
  open(
    CropScreen(
      photo: photo,
      onSave: (_) => throw const ApiException(
        'tooManyPhotos',
        wait: Duration(minutes: 59),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final save = find.descendant(
    of: find.byType(AppBottomBar),
    matching: find.byType(AppButton),
  );
  await tester.tap(save.last);
  await waitForPhoto(tester);
  expect(find.byType(AppErrorText), findsOneWidget);
  fits('обрезка');
  navigator.pop();
  await tester.pumpAndSettle();
}
