import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../l10n/translations.dart';
import '../foundation/app_colors.dart';
import '../foundation/app_map_tiles.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';
import 'app_icon_button.dart';
import 'app_map_zone.dart';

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
  const AppMapMarker.pin(this.point)
    : child = const _Pin(),
      size = 40,
      isPin = true;

  final LatLng point;
  final Widget child;
  final double size;
  final bool isPin;
}

/// Булавки и круг. Карту Яндекса не затемняем, на ней и в тёмной теме нужен
/// тёмный цвет, иначе булавку не видно.
Color _markColor(BuildContext context) =>
    AppMapTiles.canRecolor ? context.colors.primary : AppColors.light.primary;

class _Pin extends StatelessWidget {
  const _Pin();

  @override
  Widget build(BuildContext context) => Transform.translate(
    // Под остриём в рисунке пусто, поэтому чуть ниже.
    offset: const Offset(0, 5),
    child: AppIcon(AppIcons.pinFilled, size: 40, color: _markColor(context)),
  );
}

/// Карта. Занимает всё место, которое дали. Плитки приходят светлые,
/// в тёмной теме перекрашиваются здесь же, если источник это разрешает.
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
    this.areaRadius = 1000,
    this.zone,
    this.layer,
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

  /// Середина круга: «где-то здесь». [areaRadius] в метрах.
  final LatLng? area;
  final double areaRadius;

  /// Куда мастер ездит, под булавками.
  final AppMapZone? zone;

  /// Свой слой flutter_map поверх булавок: ручки у `AppZoneMap`.
  final Widget? layer;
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

  static const _minZoom = 4.0;

  /// Новый номер: загрузить карту заново.
  int _attempt = 0;
  bool _failed = false;

  /// Новый номер: картинку показать с другого места.
  int _picture = 0;

  @override
  void didUpdateWidget(AppMap old) {
    super.didUpdateWidget(old);
    // Картинка строится заново, а прежняя, уходя, закрывает свой источник:
    // из закрытого пришли бы пустые плитки.
    if (!widget.interactive &&
        (widget.center != old.center ||
            widget.area != old.area ||
            !listEquals(widget.fit, old.fit))) {
      _picture++;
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

  /// Середина и масштаб, с которых карта открывается. Считаем сами:
  /// `initialCameraFit` сначала открывает карту в другом масштабе, потом
  /// двигает, и на медленном экране новые плитки при этом пропадают.
  (LatLng, double) _start(Size size) {
    final fit = widget.fit;
    if (fit == null || fit.length < 2) return (widget.center, widget.zoom);
    final camera =
        CameraFit.coordinates(
          coordinates: fit,
          padding: widget.fitPadding,
          maxZoom: 15,
        ).fit(
          MapCamera(
            crs: const Epsg3857(),
            center: widget.center,
            zoom: widget.zoom,
            rotation: 0,
            nonRotatedSize: size,
            minZoom: _minZoom,
            maxZoom: AppMapTiles.maxZoom,
          ),
        );
    return (camera.center, camera.zoom);
  }

  void _zoom(double step) {
    final camera = _controller.camera;
    _controller.move(
      camera.center,
      (camera.zoom + step).clamp(_minZoom, AppMapTiles.maxZoom),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final interactive = widget.interactive;
    final area = widget.area;
    final onTap = widget.onTap;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: widget.label,
      container: true,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !interactive,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  if (size.isEmpty) return const SizedBox.shrink();
                  final (center, zoom) = _start(size);
                  return FlutterMap(
                    // Картинку двигать нечем, поэтому строим её заново.
                    key: interactive ? null : ValueKey(_picture),
                    mapController: interactive ? _controller : null,
                    options: MapOptions(
                      initialCenter: center,
                      initialZoom: zoom,
                      minZoom: _minZoom,
                      maxZoom: AppMapTiles.maxZoom,
                      backgroundColor: context.colors.track,
                      cameraConstraint:
                          const CameraConstraint.containLatitude(),
                      interactionOptions: InteractionOptions(
                        // Повёрнутая карта только путает.
                        flags: interactive
                            ? InteractiveFlag.all & ~InteractiveFlag.rotate
                            : InteractiveFlag.none,
                        // Курсор остаётся в поле поиска.
                        keyboardOptions: const KeyboardOptions(
                          autofocus: false,
                        ),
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
                        // Меняем именно это: с новым ключом или обёрткой слой
                        // начался бы заново, а источник у него уже закрыт.
                        tileBuilder: isDark && AppMapTiles.canRecolor
                            ? _darkTile
                            : null,
                        evictErrorTileStrategy:
                            EvictErrorTileStrategy.notVisibleRespectMargin,
                      ),
                      if (area != null)
                        CircleLayer(
                          circles: [
                            CircleMarker(
                              point: area,
                              radius: widget.areaRadius,
                              useRadiusInMeter: true,
                              color: _markColor(context)
                                  .withValues(alpha: 0.18),
                              borderColor: _markColor(context),
                              borderStrokeWidth: 2,
                            ),
                          ],
                        ),
                      if (widget.zone case final zone?) AppMapZoneLayer(zone),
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
                      ?widget.layer,
                    ],
                  );
                },
              ),
            ),
          ),
          if (widget.centerPin)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  // Нижний конец булавки ровно посередине.
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 36),
                    child: AppIcon(
                      AppIcons.pinFilled,
                      size: 48,
                      color: _markColor(context),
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

  /// Светлое становится тёмным, цвета остаются собой, но бледнее: парк
  /// зелёный, вода синяя, а булавки и аватары заметнее всего.
  static Widget _darkTile(BuildContext _, Widget tile, TileImage _) =>
      ColorFiltered(colorFilter: _darkTiles, child: tile);

  static const _darkTiles = ColorFilter.matrix(<double>[
    ...[0.07, -0.66, -0.07, 0, 192],
    ...[-0.20, -0.39, -0.07, 0, 200],
    ...[-0.20, -0.66, 0.20, 0, 202],
    ...[0, 0, 0, 1, 0],
  ]);

  Widget _failure(String text) => Center(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(text, style: context.text.small),
            ),
          ),
          if (widget.interactive)
            TextButton(
              onPressed: _retry,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSizes.touch),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                textStyle: context.text.captionStrong,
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
      color: context.colors.surface.withValues(alpha: 0.85),
      child: Text(
        AppMapTiles.attribution,
        textScaler: TextScaler.noScaling,
        style: context.text.small,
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
