import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../l10n/translations.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';
import 'app_map.dart';
import 'app_map_zone.dart';

/// Карта, на которой зону меняют пальцем или мышью.
///
/// У выбранного круга две ручки: посередине передвинуть, на краю изменить
/// размер. У остальных номер, нажатие выбирает круг. Ручки слушаются
/// и стрелок. Сам ничего не хранит: что вышло, решает тот, кто слушает.
///
/// Рядом нужны кнопки и ползунок (`AppSliderRow`): тащить удобно не всем.
class AppZoneMap extends StatelessWidget {
  const AppZoneMap({
    super.key,
    required this.zone,
    required this.selected,
    required this.onSelect,
    required this.onMove,
    required this.onResize,
    required this.onNudge,
    required this.onStep,
    required this.center,
    required this.label,
    required this.radiusText,
    this.zoom = AppMap.startZoom,
    this.fit,
    this.fitPadding = const EdgeInsets.fromLTRB(28, 28, 76, 44),
    this.controller,
    this.onTap,
    this.onAttribution,
  });

  final AppMapZone zone;

  /// Номер выбранного круга.
  final int selected;
  final ValueChanged<int> onSelect;

  /// Выбранный круг тащат: новая середина, новый радиус в метрах.
  final ValueChanged<LatLng> onMove;
  final ValueChanged<double> onResize;

  /// Стрелками: на шаг восточнее и севернее, на шаг больше или меньше.
  final void Function(int east, int north) onNudge;
  final ValueChanged<int> onStep;

  final LatLng center;
  final double zoom;
  final List<LatLng>? fit;
  final EdgeInsets fitPadding;
  final MapController? controller;
  final String label;

  /// Размер выбранного круга, «5 км», и каким он станет через шаг больше (1)
  /// или меньше (-1): читает экранный диктор.
  final String Function(int step) radiusText;

  /// Нажали мимо кругов.
  final ValueChanged<LatLng>? onTap;
  final VoidCallback? onAttribution;

  void _tap(LatLng point) {
    // Внутри нескольких: меньший, иначе под большим его не достать.
    int? found;
    for (final (index, circle) in zone.circles.indexed) {
      final isInside =
          const Haversine().distance(circle.center, point) <= circle.radius;
      if (isInside &&
          (found == null || circle.radius < zone.circles[found].radius)) {
        found = index;
      }
    }
    if (found == null) {
      onTap?.call(point);
    } else {
      onSelect(found);
    }
  }

  @override
  Widget build(BuildContext context) => AppMap(
    center: center,
    zoom: zoom,
    fit: fit,
    fitPadding: fitPadding,
    label: label,
    controller: controller,
    zone: zone,
    layer: _Handles(this),
    onTap: _tap,
    onAttribution: onAttribution,
  );
}

/// Ручки выбранного круга: подвинуть и растянуть.
class _Handles extends StatefulWidget {
  const _Handles(this.map);

  final AppZoneMap map;

  @override
  State<_Handles> createState() => _HandlesState();
}

class _HandlesState extends State<_Handles> {
  /// Ближе ручки налезли бы друг на друга.
  static const _minGap = 48.0;

  /// Куда попали пальцем: от середины круга, а для края насколько дальше
  /// радиуса. Чтобы круг не прыгал, когда за него взялись.
  Offset _grab = Offset.zero;
  double _grabRadius = 0;

  Offset _local(Offset global) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(global);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final map = widget.map;
    final camera = MapCamera.of(context);
    final circles = map.zone.circles;
    if (circles.isEmpty) return const SizedBox.shrink();

    final circle = circles[min(map.selected, circles.length - 1)];
    final center = camera.latLngToScreenOffset(circle.center);
    final radius =
        (camera.latLngToScreenOffset(circle.edge(90)) - center).distance;
    final number = map.selected + 1;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (index, other) in circles.indexed)
          if (index != map.selected)
            _at(
              camera.latLngToScreenOffset(other.center),
              _Number(index + 1, onTap: () => map.onSelect(index)),
            ),
        _at(
          center + Offset(max(radius, _minGap), 0),
          key: const ValueKey('resize'),
          _Handle(
            icon: AppIcons.resize,
            label: t('zone.resizeHandle', {'number': number}),
            value: map.radiusText,
            cursor: SystemMouseCursors.resizeLeftRight,
            onArrow: (x, y) => map.onStep(x + y),
            onStart: (at) =>
                _grabRadius = (_local(at) - center).distance - radius,
            onDrag: (at) {
              final edge = max(
                0.0,
                (_local(at) - center).distance - _grabRadius,
              );
              map.onResize(
                const Haversine().distance(
                  circle.center,
                  camera.screenOffsetToLatLng(center + Offset(edge, 0)),
                ),
              );
            },
          ),
        ),
        _at(
          center,
          key: const ValueKey('move'),
          _Handle(
            icon: AppIcons.move,
            label: t('zone.moveHandle', {'number': number}),
            filled: true,
            cursor: SystemMouseCursors.move,
            onArrow: map.onNudge,
            onStart: (at) => _grab = _local(at) - center,
            onDrag: (at) =>
                map.onMove(camera.screenOffsetToLatLng(_local(at) - _grab)),
          ),
        ),
      ],
    );
  }

  static Widget _at(Offset center, Widget child, {Key? key}) => Positioned(
    key: key,
    left: center.dx - AppSizes.touch / 2,
    top: center.dy - AppSizes.touch / 2,
    width: AppSizes.touch,
    height: AppSizes.touch,
    child: child,
  );
}

/// Номер круга, который не выбран.
class _Number extends StatelessWidget {
  const _Number(this.number, {required this.onTap});

  final int number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.t('zone.circle', {'number': number}),
    excludeSemantics: true,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _Dot(
          child: Text(
            '$number',
            textScaler: TextScaler.noScaling,
            style: context.text.label.copyWith(color: context.colors.zone),
          ),
        ),
      ),
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot({required this.child, this.filled = false, this.focused = false});

  final Widget child;
  final bool filled;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? colors.zone : colors.surface,
          shape: BoxShape.circle,
          border: Border.all(
            color: focused
                ? colors.ink
                : filled
                ? colors.surface
                : colors.zone,
            width: focused ? 4 : 2,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Ручка: её тащат, а с клавиатуры двигают стрелками.
class _Handle extends StatefulWidget {
  const _Handle({
    required this.icon,
    required this.label,
    required this.cursor,
    required this.onArrow,
    required this.onStart,
    required this.onDrag,
    this.value,
    this.filled = false,
  });

  final AppIcons icon;
  final String label;

  /// null: стрелки двигают, а не меняют число.
  final String Function(int step)? value;
  final bool filled;
  final MouseCursor cursor;
  final void Function(int x, int y) onArrow;

  /// Где палец на экране.
  final ValueChanged<Offset> onStart;
  final ValueChanged<Offset> onDrag;

  @override
  State<_Handle> createState() => _HandleState();
}

class _HandleState extends State<_Handle> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final arrow = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => (1, 0),
      LogicalKeyboardKey.arrowLeft => (-1, 0),
      LogicalKeyboardKey.arrowUp => (0, 1),
      LogicalKeyboardKey.arrowDown => (0, -1),
      _ => null,
    };
    if (arrow == null) return KeyEventResult.ignored;
    widget.onArrow(arrow.$1, arrow.$2);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    value: widget.value?.call(0),
    increasedValue: widget.value?.call(1),
    decreasedValue: widget.value?.call(-1),
    onIncrease: widget.value == null ? null : () => widget.onArrow(1, 0),
    onDecrease: widget.value == null ? null : () => widget.onArrow(-1, 0),
    child: Focus(
      onKeyEvent: _onKey,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: MouseRegion(
        cursor: widget.cursor,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          gestures: {
            _GrabRecognizer:
                GestureRecognizerFactoryWithHandlers<_GrabRecognizer>(
                  _GrabRecognizer.new,
                  (recognizer) => recognizer
                    ..onDown = ((details) =>
                        widget.onStart(details.globalPosition))
                    ..onUpdate = ((details) =>
                        widget.onDrag(details.globalPosition)),
                ),
          },
          child: _Dot(
            filled: widget.filled,
            focused: _focused,
            child: AppIcon(
              widget.icon,
              size: 20,
              color: widget.filled
                  ? context.colors.onZone
                  : context.colors.zone,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Забирает палец сразу, иначе вместе с ручкой поехала бы и карта.
class _GrabRecognizer extends PanGestureRecognizer {
  _GrabRecognizer() {
    dragStartBehavior = DragStartBehavior.down;
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
