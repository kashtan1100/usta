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

/// Место определить не вышло. Почему: [problem].
class LocationException implements Exception {
  const LocationException(this.problem);

  final LocationProblem problem;
}

/// Где человек и на сколько метров это место может быть неточным. Телефон
/// знает место до нескольких метров, а компьютер без GPS угадывает его
/// по Wi-Fi или по адресу в интернете и может ошибиться на километры.
typedef FoundLocation = ({LatLng point, double accuracy});

/// Где человек сейчас. Спрашивает разрешение, поэтому звать только
/// по нажатию. Отказ это [LocationException]. Тесты подменяют.
Future<FoundLocation> Function() findLocation = _find;

Future<FoundLocation> _find() async {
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
    return (
      point: LatLng(position.latitude, position.longitude),
      accuracy: position.accuracy,
    );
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

/// Дольше не ждём: спутники в доме могут не найтись.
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
