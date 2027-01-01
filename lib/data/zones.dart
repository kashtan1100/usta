import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../models/travel.dart';
import '../models/travel_zone.dart';
import 'api.dart';
import 'catalog.dart';
import 'json.dart';
import 'session.dart';

/// Зона вошедшего мастера и пределы для неё. Зоны других мастеров приходят
/// с каталогом: `master.zone`. При отказе бросают [ApiException].
typedef MyZone = ({TravelZone zone, ZoneLimits limits});

/// Зона вошедшего мастера и пределы для неё.
Future<MyZone> loadZone() async =>
    _fromJson(await session.request('GET', '/me/zones'));

/// Заменяет зону целиком. Без кругов: зоны больше нет.
Future<MyZone> saveZone(TravelZone zone) async {
  final json = await session.request('PUT', '/me/zones', zoneToJson(zone));
  // Зону видно в кабинете, на странице мастера и в поиске.
  unawaited(session.refresh());
  unawaited(catalog.load());
  return _fromJson(json);
}

/// Дорога от зоны мастера до [point] и примерная плата. Вход не нужен.
Future<TravelQuote> loadTravel(
  int masterId,
  LatLng? point,
) async => travelQuoteFromJson(
  await api.send(
    'GET',
    '/masters/$masterId/travel'
        '${point == null ? '' : '?lat=${point.latitude}&lng=${point.longitude}'}',
  ) as Json,
);

MyZone _fromJson(dynamic json) =>
    (zone: zoneFromJson(json as Json), limits: zoneLimitsFromJson(json));
