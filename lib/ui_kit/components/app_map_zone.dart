import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show Haversine, LatLng;

import '../foundation/app_colors.dart';
import '../foundation/app_map_tiles.dart';
import '../foundation/app_theme.dart';

/// Круг на карте, [radius] в метрах.
@immutable
class AppMapCircle {
  const AppMapCircle(this.center, this.radius);

  final LatLng center;
  final double radius;

  /// Точка на краю в сторону [bearing]: 0 север, 90 восток.
  LatLng edge(double bearing, [double extra = 0]) =>
      const Haversine().offset(center, radius + extra, bearing);

  @override
  bool operator ==(Object other) =>
      other is AppMapCircle && other.center == center && other.radius == radius;

  @override
  int get hashCode => Object.hash(center, radius);
}

/// Зона на карте: красные круги и бледный пояс [near] метров вокруг них.
/// Передать в `AppMap.zone`. Рядом с картой объяснить цвета: [AppZoneMark].
@immutable
class AppMapZone {
  const AppMapZone(this.circles, {this.near = 0, this.isBackground = false});

  final List<AppMapCircle> circles;
  final double near;

  /// Закрасить бледнее: зона здесь для справки, а главное на карте другое.
  final bool isBackground;

  AppMapZone get asBackground =>
      AppMapZone(circles, near: near, isBackground: true);

  /// Чтобы зона была видна целиком: `AppMap.fit`.
  List<LatLng> get bounds => [
    for (final circle in circles)
      for (final bearing in const [0.0, 90.0, 180.0, -90.0])
        circle.edge(bearing, near),
  ];

  @override
  bool operator ==(Object other) =>
      other is AppMapZone &&
      other.near == near &&
      other.isBackground == isBackground &&
      listEquals(other.circles, circles);

  @override
  int get hashCode => Object.hash(near, isBackground, Object.hashAll(circles));
}

/// Карта Яндекса и в тёмной теме светлая: на ней нужен цвет светлой темы.
AppColors appZoneColors(BuildContext context) =>
    AppMapTiles.canRecolor ? context.colors : AppColors.light;

/// Насколько плотно закрашена зона и полоса «чуть дальше».
const _fill = 0.45;
const _nearFill = 0.2;
const _nearLine = 0.4;

/// Во сколько раз бледнее заливка у [AppMapZone.isBackground].
const _background = 0.4;

/// Рисует [AppMapZone]. Слой карты, ставит его сам `AppMap`.
class AppMapZoneLayer extends StatefulWidget {
  const AppMapZoneLayer(this.zone, {super.key});

  final AppMapZone zone;

  @override
  State<AppMapZoneLayer> createState() => _AppMapZoneLayerState();
}

class _AppMapZoneLayerState extends State<AppMapZoneLayer> {
  late List<List<LatLng>> _inside;
  late List<List<LatLng>> _near;

  @override
  void initState() {
    super.initState();
    _outline();
  }

  @override
  void didUpdateWidget(AppMapZoneLayer old) {
    super.didUpdateWidget(old);
    if (widget.zone != old.zone) _outline();
  }

  /// Большой круг на такой карте не совсем круглый, поэтому берём точки
  /// на земле: край там же, где его считает сервер.
  void _outline() {
    final AppMapZone(:circles, :near) = widget.zone;
    List<LatLng> ring(AppMapCircle circle, double extra) => [
      for (var i = 0; i < 90; i++) circle.edge(i * 4 - 180, extra),
    ];
    _inside = [for (final circle in circles) ring(circle, 0)];
    _near = [
      if (near > 0)
        for (final circle in circles) ring(circle, near),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    List<Path> paths(List<List<LatLng>> rings) => [
      for (final ring in rings)
        Path()..addPolygon([
          for (final point in ring) camera.latLngToScreenOffset(point),
        ], true),
    ];
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ZonePainter(
          inside: paths(_inside),
          near: paths(_near),
          color: appZoneColors(context).zone,
          strength: widget.zone.isBackground ? _background : 1,
        ),
      ),
    );
  }
}

/// Всё рисуется на отдельном слое, и новое не смешивается с прежним,
/// а заменяет его. Поэтому, где круги накрыли друг друга, цвет тот же, пояс
/// под красным не просвечивает, а линия идёт только по краю всей зоны.
class _ZonePainter extends CustomPainter {
  const _ZonePainter({
    required this.inside,
    required this.near,
    required this.color,
    required this.strength,
  });

  final List<Path> inside;
  final List<Path> near;
  final Color color;

  /// Множитель заливки.
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas
      ..clipRect(area)
      ..saveLayer(area, Paint());
    _region(canvas, near, line: _nearLine, fill: _nearFill, width: 1.5);
    _region(canvas, inside, line: 1, fill: _fill, width: 2);
    canvas.restore();
  }

  void _region(
    Canvas canvas,
    List<Path> paths, {
    required double line,
    required double fill,
    required double width,
  }) {
    // Половина линии уходит под заливку, наружу остаётся [width].
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * 2
      ..strokeJoin = StrokeJoin.round
      ..blendMode = BlendMode.src
      ..color = color.withValues(alpha: line);
    final body = Paint()
      ..blendMode = BlendMode.src
      ..color = color.withValues(alpha: fill * strength);
    for (final path in paths) {
      canvas.drawPath(path, border);
    }
    for (final path in paths) {
      canvas.drawPath(path, body);
    }
  }

  @override
  bool shouldRepaint(_ZonePainter old) => true;
}

/// В зоне, чуть дальше, за её пределами.
enum AppZoneTone { inside, near, outside }

/// Кружок цвета зоны: пояснение под картой, ответ «Выезжает к вам».
class AppZoneMark extends StatelessWidget {
  const AppZoneMark(this.tone, {super.key});

  final AppZoneTone tone;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.zone;
    final (fill, line) = switch (tone) {
      AppZoneTone.inside => (color.withValues(alpha: _fill + 0.2), color),
      AppZoneTone.near => (
        color.withValues(alpha: _nearFill),
        color.withValues(alpha: _nearLine),
      ),
      AppZoneTone.outside => (null, context.colors.textSecondary),
    };
    return SizedBox.square(
      dimension: 20,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(color: line, width: 1.5),
        ),
      ),
    );
  }
}
