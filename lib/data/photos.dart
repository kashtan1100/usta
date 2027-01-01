import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'session.dart';

/// Почему фото не получилось взять. Тексты: `photo.<имя>`.
enum PhotoProblem {
  /// Человек не пустил приложение к камере.
  cameraDenied,
  noCamera,
  galleryDenied,
  tooBig,

  /// Не фото или формат, который устройство не открывает.
  wrongType,
}

/// Фото получить не вышло. Почему: [problem].
class PhotoException implements Exception {
  const PhotoException(this.problem);

  final PhotoProblem problem;

  @override
  String toString() => 'PhotoException(${problem.name})';
}

/// Загруженное фото. [isLarge]: крупнее 80 точек на экране.
/// Тесты подменяют его своим.
ImageProvider Function(String file, {bool isLarge}) photoImage = (
  file, {
  isLarge = false,
}) => NetworkImage('${api.url}/files/$file/${isLarge ? 'l' : 's'}');

/// Фото из обращения в поддержку: сервер отдаёт его только хозяину, поэтому
/// с ключом входа. Тесты подменяют его своим.
ImageProvider Function(String file, {bool isLarge}) supportImage =
    (file, {isLarge = false}) => NetworkImage(
      '${api.url}/support/files/$file/${isLarge ? 'l' : 's'}',
      headers: {
        if (session.token case final token?) 'authorization': 'Bearer $token',
      },
    );

/// Камера и галерея устройства. Тесты подменяют его своим.
PhotoSource photoSource = PhotoSource();

/// Камера и галерея устройства. Отдельно, чтобы в тестах подменить.
class PhotoSource {
  final _picker = ImagePicker();

  static bool get _isPhone =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Своей камеры у системы нет, снимает наш экран: компьютер, и браузер
  /// на нём, и Windows.
  bool get usesOwnCamera => !_isPhone;

  /// Больше приложение открывать не будет: не хватит памяти телефона.
  static const _maxBytes = 40 * 1024 * 1024;

  /// Фото с устройства. null: передумали.
  Future<Uint8List?> pick() => _take(ImageSource.gallery);

  /// Фото с системной камеры телефона. null: передумали.
  /// [isSelfie]: сразу передняя камера.
  Future<Uint8List?> shoot({bool isSelfie = true}) =>
      _take(ImageSource.camera, isSelfie: isSelfie);

  Future<Uint8List?> _take(ImageSource source, {bool isSelfie = true}) async {
    // На телефоне система уменьшит сама и заодно превратит HEIC в JPEG.
    // На Windows этого нет, а в браузере лишняя работа.
    final side = !kIsWeb && _isPhone ? 2048.0 : null;
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: source,
        maxWidth: side,
        maxHeight: side,
        imageQuality: side == null ? null : 92,
        preferredCameraDevice: isSelfie
            ? CameraDevice.front
            : CameraDevice.rear,
        // Иначе iPhone просит доступ ко всем фото сразу.
        requestFullMetadata: false,
      );
    } on PlatformException catch (error) {
      throw PhotoException(switch (error.code) {
        'camera_access_denied' ||
        'camera_access_restricted' => PhotoProblem.cameraDenied,
        'photo_access_denied' ||
        'photo_access_restricted' => PhotoProblem.galleryDenied,
        'no_available_camera' => PhotoProblem.noCamera,
        _ =>
          source == ImageSource.camera
              ? PhotoProblem.noCamera
              : PhotoProblem.wrongType,
      });
    }
    return file == null ? null : _read(file);
  }

  /// Пока была открыта камера, Android закрыл приложение ради памяти.
  /// Снимок при этом не потерялся.
  Future<Uint8List?> lost() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final file = (await _picker.retrieveLostData()).file;
      return file == null ? null : await _read(file);
    } on Exception {
      return null;
    }
  }

  static Future<Uint8List> _read(XFile file) async {
    if (await file.length() > _maxBytes) {
      throw const PhotoException(PhotoProblem.tooBig);
    }
    return file.readAsBytes();
  }
}
