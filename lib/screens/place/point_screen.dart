import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/city.dart';
import '../../data/links.dart';
import '../../data/location.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/city_button.dart';

/// Выбор точки: карта на весь экран, булавка посередине. Закрывается
/// с выбранной точкой. Макета нет.
///
/// Где человек сейчас, спрашиваем только по кнопке. Не разрешил или
/// не получилось: объясняем, и он находит место сам. Место неточное: показываем
/// круг, и выбрать можно, только когда карту сдвинули.
class PointScreen extends StatefulWidget {
  const PointScreen({
    super.key,
    this.initial,
    this.zoom = _PointScreenState._closeZoom,
  });

  /// null: начинаем с города [homeCity], и выбрать можно, только когда карту
  /// сдвинули.
  final LatLng? initial;

  /// С каким масштабом показать [initial].
  final double zoom;

  @override
  State<PointScreen> createState() => _PointScreenState();
}

class _PointScreenState extends State<PointScreen> {
  /// Чтобы разглядеть дом.
  static const _closeZoom = 17.0;

  final _map = MapController();
  late LatLng? _point = widget.initial;
  bool _locating = false;
  LocationProblem? _problem;

  /// Нашли, но с ошибкой больше [_exact].
  FoundLocation? _rough;

  /// Метров. Дальше это уже другой дом.
  static const _exact = 100.0;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _moveTo(LatLng point, double zoom) {
    _map.move(point, zoom);
    setState(() => _point = point);
  }

  /// Середина города ещё не место, поэтому выбрать её сразу нельзя.
  void _showCity(City city) {
    _map.move(city.point, AppMap.startZoom);
    setState(() {
      _point = null;
      _rough = null;
      _problem = null;
    });
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _problem = null;
      _rough = null;
    });
    FoundLocation? found;
    LocationProblem? problem;
    try {
      found = await findLocation();
    } on LocationException catch (error) {
      problem = error.problem;
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _problem = problem;
    });
    if (found == null) return;
    if (found.accuracy <= _exact) return _moveTo(found.point, _closeZoom);
    _map.move(found.point, _zoomFor(found));
    setState(() {
      _rough = found;
      _point = null;
    });
  }

  /// Чтобы круг, в котором человек может быть, был виден целиком.
  double _zoomFor(FoundLocation found) {
    final meters =
        40075016 * cos(found.point.latitude * pi / 180) / 256; // Масштаб 0.
    final size = _map.camera.nonRotatedSize.shortestSide;
    return (log(meters * size / (found.accuracy * 2.2)) / ln2).clamp(
      4.0,
      _closeZoom,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final point = _point;
    final problem = _problem;
    final rough = _rough;
    final locate = AppButton(
      label: t('map.locate'),
      kind: AppButtonKind.secondary,
      icon: AppIcons.locate,
      loading: _locating,
      onPressed: _locate,
    );
    final pick = AppButton(
      label: t('map.pick'),
      onPressed: point == null ? null : () => Navigator.of(context).pop(point),
    );
    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: AppMap(
                center: widget.initial ?? homeCity.start,
                zoom: widget.initial == null ? AppMap.startZoom : widget.zoom,
                label: t('map.move'),
                controller: _map,
                centerPin: true,
                area: rough?.point,
                areaRadius: rough?.accuracy ?? 0,
                onMoved: (point) => setState(() => _point = point),
                // Нажали на карту: булавка переезжает туда.
                onTap: (point) => _moveTo(point, _map.camera.zoom),
                onAttribution: () => openLink(AppMapTiles.attributionLink),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
              child: AppContent(
                maxWidth: double.infinity,
                child: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    const AppBackButton(),
                    Flexible(child: CityButton(onPicked: _showCity)),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: AppBottomBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [
              if (problem == null)
                Text(
                  rough == null
                      ? t('map.move')
                      : t('map.rough', {
                          'distance': t.accuracy(rough.accuracy),
                        }),
                  style: context.text.caption,
                )
              else
                Text(
                  t(problem.textKey),
                  style: context.text.caption.copyWith(
                    color: context.colors.danger,
                  ),
                ),
              // На телефоне две подписи рядом не помещаются, а на боку мало
              // места в высоту.
              if (AppLayout.of(context).isPhone) ...[
                locate,
                pick,
              ] else
                Row(
                  spacing: AppSpacing.md,
                  children: [
                    Expanded(child: locate),
                    Expanded(child: pick),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
