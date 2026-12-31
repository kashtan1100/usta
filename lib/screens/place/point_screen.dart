import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/links.dart';
import '../../data/location.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Выбор точки: карта на весь экран, булавка посередине. Закрывается
/// с выбранной точкой. Макета нет.
///
/// Где человек сейчас, спрашиваем только по кнопке. Не разрешил или
/// не получилось: объясняем, и он находит место сам.
class PointScreen extends StatefulWidget {
  const PointScreen({super.key, this.initial});

  /// null: начинаем с Ташкента, и выбрать можно, только когда карту сдвинули.
  final LatLng? initial;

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

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _moveTo(LatLng point, double zoom) {
    _map.move(point, zoom);
    setState(() => _point = point);
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _problem = null;
    });
    LatLng? found;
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
    if (found != null) _moveTo(found, _closeZoom);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final point = _point;
    final problem = _problem;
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: AppMap(
                center: widget.initial ?? AppMap.start,
                zoom: widget.initial == null ? AppMap.startZoom : _closeZoom,
                label: t('map.move'),
                controller: _map,
                centerPin: true,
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
              child: const AppContent(
                maxWidth: double.infinity,
                child: Row(children: [AppBackButton()]),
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
                Text(t('map.move'), style: AppText.caption)
              else
                Text(
                  t(problem.textKey),
                  style: AppText.caption.copyWith(color: AppColors.danger),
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
