import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../l10n/translations.dart';
import '../foundation/app_colors.dart';
import '../foundation/app_map_tiles.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_icon.dart';
import 'app_icon_button.dart';

/// То, что лежит на карте: аватар мастера, булавка. [size] без учёта
/// размера шрифта, нажимаемое не меньше 44.
class AppMapMarker {
  const AppMapMarker({
    required this.point,
    required this.child,
    this.size = AppSizes.touch,
    this.isPin = false,
  });

  /// Булавка: на точку показывает её нижний конец.
  AppMapMarker.pin(this.point, {Color color = AppColors.primary})
    // Под остриём в рисунке пусто, поэтому чуть ниже.
    : child = Transform.translate(
        offset: const Offset(0, 5),
        child: AppIcon(AppIcons.pinFilled, size: 40, color: color),
      ),
      size = 40,
      isPin = true;

  final LatLng point;
  final Widget child;
  final double size;
  final bool isPin;
}

/// Карта. Занимает всё место, которое дали.
///
/// С [interactive] false это просто картинка: внутри карточек и форм, чтобы
/// не мешала прокрутке. Двигать карту из кода: [controller].
///
/// Плитки не загрузились: говорит об этом и предлагает повторить. Экран
/// при этом должен работать и без карты.
class AppMap extends StatefulWidget {
  const AppMap({
    super.key,
    required this.center,
    required this.label,
    this.zoom = 15,
    this.fit,
    this.fitPadding = const EdgeInsets.all(_fitGap),
    this.controller,
    this.markers = const [],
    this.area,
    this.interactive = true,
    this.centerPin = false,
    this.onMoved,
    this.onTap,
    this.onAttribution,
  });

  /// Ташкент: пока не знаем, где человек.
  static const start = LatLng(41.311, 69.279);
  static const startZoom = 11.0;

  final LatLng center;

  /// Читает экранный диктор: сама карта для него пустая.
  final String label;
  final double zoom;

  /// Показать все эти точки сразу. Важнее, чем [center] и [zoom].
  final List<LatLng>? fit;

  /// Сколько места оставить вокруг [fit]: снизу может лежать карточка.
  final EdgeInsets fitPadding;
  static const _fitGap = 56.0;
  final MapController? controller;
  final List<AppMapMarker> markers;

  /// Середина круга в километр: «где-то здесь».
  final LatLng? area;
  final bool interactive;

  /// Булавка всегда посередине, двигают под ней карту.
  final bool centerPin;

  /// Человек сдвинул карту. Из кода не считается.
  final ValueChanged<LatLng>? onMoved;
  final ValueChanged<LatLng>? onTap;

  /// Нажали подпись об авторах карты.
  final VoidCallback? onAttribution;

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> {
  late final MapController _controller = widget.controller ?? MapController();
  TileProvider _tiles = AppMapTiles.provider();

  /// Новый номер: загрузить карту заново.
  int _attempt = 0;
  bool _failed = false;

  @override
  void didUpdateWidget(AppMap old) {
    super.didUpdateWidget(old);
    // Картинка строится заново, а прежняя, уходя, закрывает свой источник:
    // из закрытого пришли бы пустые плитки.
    if (!widget.interactive &&
        (widget.center != old.center || widget.area != old.area)) {
      _tiles = AppMapTiles.provider();
      _failed = false;
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _onTileError(Object _, Object _, StackTrace? _) {
    if (_failed) return;
    _failed = true;
    // Ошибка может прийти, пока экран строится.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) setState(() {});
      })
      ..ensureVisualUpdate();
  }

  void _retry() => setState(() {
    _tiles = AppMapTiles.provider();
    _attempt++;
    _failed = false;
  });

  void _zoom(double step) {
    final camera = _controller.camera;
    _controller.move(
      camera.center,
      (camera.zoom + step).clamp(4, AppMapTiles.maxZoom),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final interactive = widget.interactive;
    final area = widget.area;
    final fit = widget.fit;
    final onTap = widget.onTap;
    return Semantics(
      label: widget.label,
      container: true,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !interactive,
              child: FlutterMap(
                // Картинку двигать нечем, поэтому строим её заново.
                key: interactive ? null : ValueKey((widget.center, area)),
                mapController: interactive ? _controller : null,
                options: MapOptions(
                  initialCenter: widget.center,
                  initialZoom: widget.zoom,
                  initialCameraFit: fit == null || fit.length < 2
                      ? null
                      : CameraFit.coordinates(
                          coordinates: fit,
                          padding: widget.fitPadding,
                          maxZoom: 15,
                        ),
                  minZoom: 4,
                  maxZoom: AppMapTiles.maxZoom,
                  backgroundColor: AppColors.track,
                  cameraConstraint: const CameraConstraint.containLatitude(),
                  interactionOptions: InteractionOptions(
                    // Повёрнутая карта только путает.
                    flags: interactive
                        ? InteractiveFlag.all & ~InteractiveFlag.rotate
                        : InteractiveFlag.none,
                    // Курсор остаётся в поле поиска.
                    keyboardOptions: const KeyboardOptions(autofocus: false),
                  ),
                  onPositionChanged: (camera, byUser) {
                    if (byUser) widget.onMoved?.call(camera.center);
                  },
                  onTap: onTap == null ? null : (_, point) => onTap(point),
                ),
                children: [
                  TileLayer(
                    key: ValueKey(_attempt),
                    urlTemplate: AppMapTiles.url,
                    tileProvider: _tiles,
                    maxNativeZoom: AppMapTiles.maxZoom.toInt(),
                    errorTileCallback: _onTileError,
                    evictErrorTileStrategy:
                        EvictErrorTileStrategy.notVisibleRespectMargin,
                  ),
                  if (area != null)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: area,
                          radius: 1000,
                          useRadiusInMeter: true,
                          color: AppColors.primary.withValues(alpha: 0.18),
                          borderColor: AppColors.primary,
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      for (final marker in widget.markers)
                        Marker(
                          point: marker.point,
                          width: marker.size,
                          height: marker.size,
                          alignment: marker.isPin
                              ? Alignment.topCenter
                              : Alignment.center,
                          child: marker.child,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (widget.centerPin)
            const Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  // Нижний конец булавки ровно посередине.
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 36),
                    child: AppIcon(
                      AppIcons.pinFilled,
                      size: 48,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
          if (_failed)
            Positioned(
              left: 0,
              right: 0,
              bottom: interactive ? AppSizes.touch : 28,
              child: _failure(t('map.failed')),
            ),
          Positioned(right: 0, bottom: 0, child: _attribution()),
          if (interactive)
            Positioned(
              right: AppSpacing.page,
              top: 0,
              bottom: 0,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    AppIconButton(
                      icon: AppIcons.plus,
                      label: t('map.zoomIn'),
                      onPressed: () => _zoom(1),
                    ),
                    AppIconButton(
                      icon: AppIcons.minus,
                      label: t('map.zoomOut'),
                      onPressed: () => _zoom(-1),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _failure(String text) => Center(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(text, style: AppText.small),
            ),
          ),
          if (widget.interactive)
            TextButton(
              onPressed: _retry,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSizes.touch),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                textStyle: AppText.captionStrong,
              ),
              child: Text(context.t('common.retry')),
            ),
        ],
      ),
    ),
  );

  Widget _attribution() {
    final text = Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      color: AppColors.surface.withValues(alpha: 0.85),
      child: Text(
        AppMapTiles.attribution,
        textScaler: TextScaler.noScaling,
        style: AppText.small,
      ),
    );
    final onTap = widget.onAttribution;
    if (onTap == null || !widget.interactive) return text;
    return Semantics(
      link: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: SizedBox(
            height: AppSizes.touch,
            child: Align(alignment: Alignment.bottomRight, child: text),
          ),
        ),
      ),
    );
  }
}
