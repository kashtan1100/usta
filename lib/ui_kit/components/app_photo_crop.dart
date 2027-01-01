import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../foundation/app_theme.dart';

/// Какой квадрат взять из фото. [center] в точках самого фото, [zoom] 1:
/// самый большой квадрат, который в него помещается.
@immutable
class AppCrop {
  const AppCrop({required this.center, this.zoom = 1});

  AppCrop.middle(Size photo) : this(center: photo.center(Offset.zero));

  static const maxZoom = 4.0;

  final Offset center;
  final double zoom;

  /// Какой кусок фото останется.
  Rect rect(Size photo) => Rect.fromCenter(
    center: center,
    width: photo.shortestSide / zoom,
    height: photo.shortestSide / zoom,
  );

  /// То же, но квадрат не выходит за край фото.
  AppCrop inside(Size photo) {
    final zoom = this.zoom.clamp(1.0, maxZoom);
    final half = photo.shortestSide / zoom / 2;
    return AppCrop(
      zoom: zoom,
      center: Offset(
        center.dx.clamp(half, max(half, photo.width - half)),
        center.dy.clamp(half, max(half, photo.height - half)),
      ),
    );
  }
}

/// Выбрать квадрат из фото: двигают пальцем или мышью, приближают щипком
/// или колесом. То, что за скруглением, затемнено: на аватаре его не видно.
class AppPhotoCrop extends StatefulWidget {
  const AppPhotoCrop({
    super.key,
    required this.photo,
    required this.crop,
    required this.onChanged,
    required this.label,
  });

  final ui.Image photo;
  final AppCrop crop;
  final ValueChanged<AppCrop> onChanged;

  /// Читает экранный диктор.
  final String label;

  @override
  State<AppPhotoCrop> createState() => _AppPhotoCropState();
}

class _AppPhotoCropState extends State<AppPhotoCrop> {
  late AppCrop _start;

  /// Точка фото под пальцами в начале жеста: она за ними и ходит.
  late Offset _held;

  Size get _photo =>
      Size(widget.photo.width.toDouble(), widget.photo.height.toDouble());

  /// Место на экране в точку фото.
  Offset _at(Offset position, AppCrop crop, double side) {
    final rect = crop.rect(_photo);
    return rect.topLeft + position * (rect.width / side);
  }

  /// Приближает так, чтобы точка фото [held] осталась под [position].
  void _move(Offset held, Offset position, double zoom, double side) {
    zoom = zoom.clamp(1.0, AppCrop.maxZoom);
    final width = _photo.shortestSide / zoom;
    final topLeft = held - position * (width / side);
    widget.onChanged(
      AppCrop(
        zoom: zoom,
        center: topLeft + Offset(width / 2, width / 2),
      ).inside(_photo),
    );
  }

  void _onSignal(PointerSignalEvent event, double side) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _move(
        _at(event.localPosition, widget.crop, side),
        event.localPosition,
        widget.crop.zoom * exp(-event.scrollDelta.dy / 400),
        side,
      );
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = constraints.biggest.shortestSide;
      return Center(
        child: Semantics(
          image: true,
          label: widget.label,
          child: Listener(
            onPointerSignal: (event) => _onSignal(event, side),
            child: RawGestureDetector(
              gestures: {
                _EagerScale: GestureRecognizerFactoryWithHandlers<_EagerScale>(
                  _EagerScale.new,
                  (gesture) => gesture
                    ..onStart = (details) {
                      _start = widget.crop;
                      _held = _at(details.localFocalPoint, _start, side);
                    }
                    ..onUpdate = (details) => _move(
                      _held,
                      details.localFocalPoint,
                      _start.zoom * details.scale,
                      side,
                    ),
                ),
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.move,
                child: CustomPaint(
                  size: Size.square(side),
                  painter: _CropPainter(
                    widget.photo,
                    widget.crop.rect(_photo),
                    context.colors.background,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Забирает касание сразу, иначе вместе с фото поедет и весь экран.
class _EagerScale extends ScaleGestureRecognizer {
  _EagerScale() : super(dragStartBehavior: DragStartBehavior.down);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// Рисует выбранный кусок фото.
class _CropPainter extends CustomPainter {
  const _CropPainter(this.photo, this.rect, this.shade);

  final ui.Image photo;
  final Rect rect;
  final Color shade;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawImageRect(
      photo,
      rect,
      box,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(box)
        ..addRRect(
          RRect.fromRectAndRadius(box, Radius.circular(size.width * 0.3)),
        ),
      Paint()..color = shade.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.photo != photo || old.rect != rect || old.shade != shade;
}
