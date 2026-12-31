import 'dart:math';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'http.dart';
import 'payments.dart';
import 'schedule.dart';

/// Куда мастер ездит и сколько стоит дорога, если это дальше.

typedef Point = ({double lat, double lng});
typedef Zone = ({double lat, double lng, double radiusKm});

/// Попадает ли точка в зону мастера.
enum TravelLevel {
  /// Туда он ездит.
  inside,

  /// Чуть дальше, в поясе. Правила те же, что внутри.
  near,

  /// За пределами: о проезде договариваются.
  outside,

  /// Зона есть, а точки у клиента нет. Договариваются, как за пределами.
  unknown;

  /// Такая заявка ждёт ответа, а сама не закрепляется никогда.
  bool get isNegotiable => this == outside || this == unknown;
}

/// Дорога до точки, в целых километрах: этого хватает для цены, а точный
/// адрес по ним не узнать. У [TravelLevel.unknown] их нет.
class Travel {
  const Travel(this.level, {this.km, this.beyondKm});

  final TravelLevel level;

  /// До центра ближайшего круга.
  final int? km;

  /// Сколько из этого дальше пояса. Внутри и в поясе 0.
  final int? beyondKm;
}

/// Лучший уровень по всем кругам. null: зоны у мастера нет.
Travel? travelTo(Point? point, List<Zone> zones, double nearKm) {
  if (zones.isEmpty) return null;
  if (point == null) return const Travel(TravelLevel.unknown);
  // Ближайший круг это тот, до края которого меньше, а не до центра.
  final (toEdge, toCenter) = [
    for (final zone in zones)
      if (kilometers(point, (lat: zone.lat, lng: zone.lng)) case final km)
        (km - zone.radiusKm, km),
  ].reduce((a, b) => b.$1 < a.$1 ? b : a);
  final level = toEdge <= 0
      ? TravelLevel.inside
      : toEdge <= nearKm
      ? TravelLevel.near
      : TravelLevel.outside;
  return Travel(
    level,
    km: toCenter.round(),
    beyondKm: level == TravelLevel.outside ? (toEdge - nearKm).ceil() : 0,
  );
}

/// По прямой. Радиус Земли тот же, что в приложении (latlong2, Haversine):
/// край круга на карте и здесь один.
double kilometers(Point from, Point to) {
  double rad(double degrees) => degrees * pi / 180;
  double half(double angle) => pow(sin(angle / 2), 2).toDouble();
  final a =
      half(rad(to.lat - from.lat)) +
      cos(rad(from.lat)) * cos(rad(to.lat)) * half(rad(to.lng - from.lng));
  return 2 * 6378.137 * asin(min(1, sqrt(a)));
}

/// Какую цену подсказать. null, если расстояния не знаем.
int? suggestedPrice(int? beyondKm, Settings settings) {
  if (beyondKm == null || beyondKm == 0) return null;
  final step = max(1, settings['travel_step']);
  final sum = settings['travel_base'] + settings['travel_per_km'] * beyondKm;
  return min(
    max((sum / step).ceil() * step, settings['travel_min']),
    settings['travel_max'],
  );
}

/// Зона мастера. Центры уже округлены, других в базе нет.
Future<({List<Zone> zones, double nearKm})> loadZones(
  Session db,
  int master,
) async {
  final rows = await db.rows(
    'SELECT m.near_km, z.lat, z.lng, z.radius_km FROM masters m '
    'LEFT JOIN master_zones z ON z.master_id = m.id '
    'WHERE m.id = @id ORDER BY z.id',
    {'id': master},
  );
  if (rows.isEmpty) throw ApiError.notFound;
  return (
    zones: [
      for (final row in rows)
        if (row['lat'] != null)
          (
            lat: row['lat'] as double,
            lng: row['lng'] as double,
            radiusKm: row['radius_km'] as double,
          ),
    ],
    nearKm: rows.first['near_km'] as double,
  );
}

/// Зона мастера `m` для его JSON в каталоге.
const zonesJson = '''
  coalesce((SELECT jsonb_agg(jsonb_build_object(
    'lat', lat, 'lng', lng, 'radiusKm', radius_km) ORDER BY id)
    FROM master_zones WHERE master_id = m.id), '[]')''';

/// Зона вошедшего мастера и дорога до мастера для клиента.
void addZoneRoutes(Router router, Pool<void> db, Payments payments) {
  router.get('/me/zones', (Request request) async {
    return json(await _loadMine(db, await requireMaster(request, db)));
  });

  // Зона целиком. Пустой список: зоны нет, всё как раньше.
  router.put('/me/zones', (Request request) async {
    final user = await requireMaster(request, db);
    final body = await readJson(request);
    await db.runTx((tx) async {
      // Заявка берёт ту же строку: зона посередине расчёта не сменится.
      await tx.rows(
        'SELECT 1 AS yes FROM masters WHERE id = @id FOR NO KEY UPDATE',
        {'id': user},
      );
      final settings = await Settings.load(tx);
      final zones = _readZones(body['zones'], settings);
      final near = _km(body['nearKm'], 0, settings['zone_near_max_km']);
      await tx.rows('UPDATE masters SET near_km = @near WHERE id = @id', {
        'near': near,
        'id': user,
      });
      await tx.rows('DELETE FROM master_zones WHERE master_id = @id', {
        'id': user,
      });
      for (final zone in zones) {
        await tx.rows(
          '''
          INSERT INTO master_zones (master_id, lat, lng, radius_km)
          SELECT @id, (p ->> 'lat')::float8, (p ->> 'lng')::float8, @radius
          FROM rough_point(@lat::float8, @lng::float8) AS p
          ''',
          {
            'id': user,
            'lat': zone.lat,
            'lng': zone.lng,
            'radius': zone.radiusKm,
          },
        );
      }
    });
    return json(await _loadMine(db, user));
  });

  // Клиент спрашивает до заявки, ничего не сохраняем. Без точки: unknown.
  router.get('/masters/<id|[0-9]+>/travel', (Request request, String id) async {
    final query = request.url.queryParameters;
    final point = {
      for (final key in ['lat', 'lng'])
        if (query[key] case final text?)
          key: switch (double.tryParse(text)) {
            final number? when number.isFinite => number,
            _ => throw ApiError.badRequest,
          },
    }.point();
    final master = int.tryParse(id) ?? (throw ApiError.notFound);
    final (:zones, :nearKm) = await loadZones(db, master);
    final settings = await Settings.load(db);
    final travel = travelTo(point, zones, nearKm);
    return json({
      'level': travel?.level.name,
      'negotiable': travel?.level.isNegotiable ?? false,
      'distanceKm': travel?.km,
      'beyondKm': travel?.beyondKm,
      'suggestedPrice': suggestedPrice(travel?.beyondKm, settings),
      // Нет: доплату мастер назвать не сможет, только принять так.
      'canPay': payments.isOn,
    });
  });
}

List<Zone> _readZones(Object? value, Settings settings) {
  if (value is! List) throw ApiError.badRequest;
  if (value.length > settings['zones_max']) {
    throw ApiError(409, 'tooManyZones', {'max': settings['zones_max']});
  }
  return [
    for (final item in value)
      if (item case final Map<String, dynamic> zone)
        if (zone.point() case final point?)
          (
            lat: point.lat,
            lng: point.lng,
            radiusKm: _km(
              zone['radiusKm'],
              settings['zone_min_km'],
              settings['zone_max_km'],
            ),
          )
        else
          throw ApiError.badRequest
      else
        throw ApiError.badRequest,
  ];
}

/// Километры с точностью до ста метров.
double _km(Object? value, int min, int max) {
  if (value is! num) throw ApiError.badRequest;
  if (!(value >= min && value <= max)) {
    throw ApiError(409, 'zoneSize', {'min': min, 'max': max});
  }
  return (value * 10).round() / 10;
}

Future<Row> _loadMine(Session db, int master) async {
  final (:zones, :nearKm) = await loadZones(db, master);
  final settings = await Settings.load(db);
  return {
    'zones': [
      for (final zone in zones)
        {'lat': zone.lat, 'lng': zone.lng, 'radiusKm': zone.radiusKm},
    ],
    'nearKm': nearKm,
    'limits': {
      'zones': settings['zones_max'],
      'minKm': settings['zone_min_km'],
      'maxKm': settings['zone_max_km'],
      'nearMaxKm': settings['zone_near_max_km'],
    },
  };
}
