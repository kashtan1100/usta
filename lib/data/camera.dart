import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'photos.dart';

/// Камера компьютера. Тесты подменяют её своей.
PhotoCamera Function() createCamera = PhotoCamera.new;

/// Камера компьютера: в браузере и на Windows. На телефоне снимает системная,
/// поэтому пакет `camera` целиком не нужен: он просит на Android разрешения
/// на камеру и запись файлов.
class PhotoCamera {
  CameraPlatform get _platform => CameraPlatform.instance;

  List<CameraDescription> _cameras = const [];
  int _selected = 0;
  int? _id;
  Size _size = const Size(4, 3);
  bool _isClosed = false;

  /// Есть на что переключить.
  bool get hasOther => _cameras.length > 1;

  /// Ширина и высота того, что видит камера.
  Size get size => _size;

  /// Включает камеру.
  Future<void> open() => _guard(() async {
    if (_cameras.isEmpty) {
      _cameras = await _platform.availableCameras();
      if (_cameras.isEmpty) {
        throw const PhotoException(PhotoProblem.noCamera);
      }
      final front = _cameras.indexWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
      );
      if (front > 0) _selected = front;
    }
    if (_isClosed) return;
    final id = _id = await _platform.createCameraWithSettings(
      _cameras[_selected],
      const MediaSettings(resolutionPreset: ResolutionPreset.high),
    );
    final ready = _platform.onCameraInitialized(id).first;
    await _platform.initializeCamera(id);
    final event = await ready.timeout(const Duration(seconds: 10));
    if (event.previewWidth > 0 && event.previewHeight > 0) {
      _size = Size(event.previewWidth, event.previewHeight);
    }
    // Экран закрыли, пока камера включалась.
    if (_isClosed) await _release();
  });

  /// Переключает на следующую камеру.
  Future<void> next() async {
    await _release();
    _selected = (_selected + 1) % _cameras.length;
    await open();
  }

  /// Что камера видит сейчас.
  Widget preview() => _platform.buildPreview(_id!);

  /// Снимает фото.
  Future<Uint8List> shoot() => _guard(() async {
    final file = await _platform.takePicture(_id!);
    return file.readAsBytes();
  });

  /// Выключает камеру, огонёк на ней гаснет.
  Future<void> close() async {
    _isClosed = true;
    await _release();
  }

  Future<void> _release() async {
    final id = _id;
    _id = null;
    if (id == null) return;
    try {
      await _platform.dispose(id);
    } on Exception {
      // Уже выключена.
    }
  }

  /// Ошибку камеры переводит в [PhotoException].
  Future<T> _guard<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on CameraException catch (error) {
      await _release();
      throw _problem(error.code);
    } on PlatformException catch (error) {
      await _release();
      throw _problem(error.code);
    } on TimeoutException {
      await _release();
      throw const PhotoException(PhotoProblem.noCamera);
    }
  }

  static PhotoException _problem(String code) {
    final text = code.toLowerCase();
    return PhotoException(
      text.contains('denied') || text.contains('notallowed')
          ? PhotoProblem.cameraDenied
          : PhotoProblem.noCamera,
    );
  }
}
