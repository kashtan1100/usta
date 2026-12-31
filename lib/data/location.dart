import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Почему не узнали, где человек. Текст в переводах: `location.<имя>`.
enum LocationProblem {
  /// Не разрешил сейчас, можно спросить ещё раз.
  denied,

  /// Запретил совсем: изменить можно только в настройках.
  blocked,

  /// Геолокация выключена на устройстве.
  off,

  /// Не получилось: нет сигнала, устройство не умеет.
  failed;

  String get textKey => 'location.$name';
}

class LocationException implements Exception {
  const LocationException(this.problem);

  final LocationProblem problem;
}

/// Где человек сейчас. Спрашивает разрешение, поэтому звать только
/// по нажатию. Отказ это [LocationException]. Тесты подменяют.
Future<LatLng> Function() findLocation = _find;

Future<LatLng> _find() async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationException(LocationProblem.denied);
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(LocationProblem.blocked);
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException(LocationProblem.off);
    }
    final position = await _position();
    return LatLng(position.latitude, position.longitude);
  } on LocationException {
    rethrow;
  } on PermissionDeniedException {
    throw const LocationException(LocationProblem.denied);
  } on LocationServiceDisabledException {
    throw const LocationException(LocationProblem.off);
  } catch (_) {
    // Не успели, нет датчика или на этой системе не работает.
    throw const LocationException(LocationProblem.failed);
  }
}

const _timeLimit = Duration(seconds: 15);

Future<Position> _position() async {
  try {
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: _timeLimit,
      ),
    );
  } on PermissionDeniedException {
    rethrow;
  } catch (_) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) rethrow;
    // Службы Google предлагают «точность» со сбором данных. Отказались или
    // служб нет совсем: место знает и сам телефон.
    return Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(
        forceLocationManager: true,
        timeLimit: _timeLimit,
      ),
    );
  }
}
