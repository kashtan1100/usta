import 'package:latlong2/latlong.dart';

/// Попадает ли точка в зону мастера. Те же уровни у сервера:
/// `server/lib/zones.dart`.
enum TravelLevel {
  /// Туда он ездит.
  inside,

  /// Чуть дальше, в поясе. Правила те же, что внутри.
  near,

  /// За пределами: о плате за проезд договариваются.
  outside,

  /// Зона есть, а точки у клиента нет. Договариваются, как за пределами.
  unknown;

  /// Такая заявка сама не закрепляется.
  bool get isNegotiable => this == outside || this == unknown;
}

/// Круг: «езжу на [radiusKm] вокруг [center]».
class ZoneCircle {
  const ZoneCircle({required this.center, required this.radiusKm});

  final LatLng center;
  final double radiusKm;

  ZoneCircle copyWith({LatLng? center, double? radiusKm}) => ZoneCircle(
    center: center ?? this.center,
    radiusKm: radiusKm ?? this.radiusKm,
  );

  @override
  bool operator ==(Object other) =>
      other is ZoneCircle &&
      other.center == center &&
      other.radiusKm == radiusKm;

  @override
  int get hashCode => Object.hash(center, radiusKm);
}

/// Куда мастер ездит: круги и один на всех пояс «чуть дальше».
/// Без кругов зоны нет, и мастер едет куда угодно.
class TravelZone {
  const TravelZone({
    this.circles = const [],
    this.nearKm = 0,
    this.isStrict = false,
  });

  final List<ZoneCircle> circles;

  /// Ширина пояса. 0: пояса нет.
  final double nearKm;

  /// «Только мой район»: дальше мастер не едет и не договаривается.
  final bool isStrict;

  bool get isEmpty => circles.isEmpty;
  bool get isNotEmpty => circles.isNotEmpty;

  /// Лучший уровень по всем кругам, как на сервере. null: зоны нет.
  TravelLevel? levelAt(LatLng? point) {
    if (isEmpty) return null;
    if (point == null) return TravelLevel.unknown;
    final toEdge = [
      for (final circle in circles)
        zoneKilometers(circle.center, point) - circle.radiusKm,
    ].reduce((a, b) => b < a ? b : a);
    return toEdge <= 0
        ? TravelLevel.inside
        : toEdge <= nearKm
        ? TravelLevel.near
        : TravelLevel.outside;
  }

  /// Приедет ли на обычных условиях. Без зоны приедет куда угодно.
  bool comesTo(LatLng point) => !(levelAt(point)?.isNegotiable ?? false);

  /// Точно не поедет, сколько ни предлагай.
  bool refuses(LatLng? point) =>
      isStrict && levelAt(point) == TravelLevel.outside;

  TravelZone copyWith({
    List<ZoneCircle>? circles,
    double? nearKm,
    bool? isStrict,
  }) => TravelZone(
    circles: circles ?? this.circles,
    nearKm: nearKm ?? this.nearKm,
    isStrict: isStrict ?? this.isStrict,
  );

  @override
  bool operator ==(Object other) =>
      other is TravelZone &&
      other.nearKm == nearKm &&
      other.isStrict == isStrict &&
      other.circles.length == circles.length &&
      circles.indexed.every((item) => other.circles[item.$1] == item.$2);

  @override
  int get hashCode => Object.hash(nearKm, isStrict, Object.hashAll(circles));
}

/// Сколько чего разрешает сервер.
class ZoneLimits {
  const ZoneLimits({
    required this.circles,
    required this.minKm,
    required this.maxKm,
    required this.nearMaxKm,
  });

  final int circles;
  final double minKm;
  final double maxKm;
  final double nearMaxKm;
}

/// Как считает сервер, без округления: край круга на карте и там один.
double zoneKilometers(LatLng from, LatLng to) =>
    const Distance(calculator: Haversine(), roundResult: false)(from, to) /
    1000;

/// Сервер хранит середину круга только такой, до 0,01 градуса. Округлять
/// сразу, пока круг двигают: иначе после сохранения он прыгнет.
LatLng zoneCenter(LatLng point) => LatLng(
  (point.latitude * 100).round() / 100,
  (point.longitude * 100).round() / 100,
);
