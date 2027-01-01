import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/api.dart';
import '../../data/city.dart';
import '../../data/links.dart';
import '../../data/session.dart';
import '../../data/zones.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../l10n/zone_labels.dart';
import '../../models/travel_zone.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/city_button.dart';
import '../place/point_screen.dart';
import 'km_steps.dart';
import 'zone_legend.dart';

/// «Куда выезжаю»: мастер отмечает на карте, куда ездит. Макета нет.
///
/// Круги можно тащить по карте, а можно менять кнопками и ползунком. На
/// сервер зона уходит целиком по «Сохранить». Без кругов зоны нет, и мастер
/// едет куда угодно, как раньше.
class ZoneScreen extends StatefulWidget {
  const ZoneScreen({super.key, this.isOffer = false});

  /// Последний шаг анкеты нового мастера, его можно пропустить.
  final bool isOffer;

  @override
  State<ZoneScreen> createState() => _ZoneScreenState();
}

class _ZoneScreenState extends State<ZoneScreen> {
  /// Размер нового круга.
  static const _newKm = 5.0;

  /// Сколько места оставить вокруг зоны: справа кнопки карты.
  static const _fitPadding = EdgeInsets.fromLTRB(28, 28, 76, 44);

  final _map = MapController();

  /// Карта переживает поворот экрана: она переезжает из колонки в ряд.
  final _mapKey = GlobalKey();

  /// Что лежит на сервере. null, пока не загрузили.
  TravelZone? _saved;
  late ZoneLimits _limits;

  /// С правками.
  TravelZone _zone = const TravelZone();
  int _selected = 0;

  /// Пояс до «Только мой район»: выключат, и он вернётся.
  double _nearBefore = 0;
  ApiException? _error;
  bool _saving = false;

  /// Сам перевёл карту в другой город: первый круг нужен там.
  bool _isCityPicked = false;

  /// Есть несохранённые правки.
  bool get _isDirty => _saved != null && _zone != _saved;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  /// Пояс без кругов ничего не значит.
  static TravelZone _clean(TravelZone zone) =>
      zone.isEmpty ? const TravelZone() : zone;

  void _accept(MyZone loaded) {
    _saved = _zone = _clean(loaded.zone);
    _limits = loaded.limits;
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final loaded = await loadZone();
      if (mounted) setState(() => _accept(loaded));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    String message;
    var isDone = false;
    try {
      final saved = await saveZone(_zone);
      if (!mounted) return;
      _accept(saved);
      isDone = true;
      message = context.t('profile.saved');
    } on ApiException catch (error) {
      if (!mounted) return;
      message = context.t.error(error);
    }
    setState(() => _saving = false);
    showAppMessage(context, message);
    if (isDone && widget.isOffer) Navigator.of(context).pop();
  }

  /// Уходят с несохранённым: спросить.
  Future<void> _askToLeave() async {
    final t = context.t;
    final leave = await showAppConfirm(
      context,
      title: t('zone.leaveTitle'),
      text: t('zone.leaveText'),
      confirmLabel: t('zone.leave'),
      cancelLabel: t('zone.stay'),
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  /// Пока сохраняем, правки не принимаем: ответ сервера их бы затёр.
  void _set(TravelZone zone, {int? selected}) {
    if (_saving) return;
    setState(() {
      _zone = _clean(zone);
      _selected = selected ?? _selected;
    });
  }

  void _change(ZoneCircle Function(ZoneCircle circle) change) => _set(
    _zone.copyWith(
      circles: [
        for (final (index, circle) in _zone.circles.indexed)
          index == _selected ? change(circle) : circle,
      ],
    ),
  );

  void _move(LatLng point) =>
      _change((circle) => circle.copyWith(center: zoneCenter(point)));

  /// Сдвигает круг стрелками клавиатуры.
  void _nudge(int east, int north) => _change(
    (circle) => circle.copyWith(
      center: zoneCenter(
        LatLng(
          circle.center.latitude + north / 100,
          circle.center.longitude + east / 100,
        ),
      ),
    ),
  );

  void _setStrict(bool isStrict) {
    if (_saving) return;
    if (isStrict) _nearBefore = _zone.nearKm;
    _set(
      _zone.copyWith(isStrict: isStrict, nearKm: isStrict ? 0 : _nearBefore),
    );
  }

  late final _radii = kmSteps(_limits.minKm, _limits.maxKm);
  late final _nears = kmSteps(0, _limits.nearMaxKm);

  void _resize(double km) => _change(
    (circle) => circle.copyWith(radiusKm: _radii[nearestStep(_radii, km)]),
  );

  void _step(int by) => _resize(_stepped(by));

  double _stepped(int by) {
    final now = nearestStep(_radii, _zone.circles[_selected].radiusKm);
    return _radii[(now + by).clamp(0, _radii.length - 1)];
  }

  /// Первый круг там, где мастер отметил себя, или в городе, который он
  /// выбрал на карте. Остальные посередине карты
  /// или, если там уже занято, рядом с выбранным.
  void _add([LatLng? point]) {
    if (_saving || _zone.circles.length >= _limits.circles) return;
    final km = _newKm.clamp(_limits.minKm, _limits.maxKm);
    final center =
        point ??
        (_zone.isEmpty
            ? (_isCityPicked ? null : session.ownMaster?.point) ??
                  _map.camera.center
            : _freePlace(km));
    _set(
      _zone.copyWith(
        circles: [
          ..._zone.circles,
          ZoneCircle(center: zoneCenter(center), radiusKm: km),
        ],
      ),
      selected: _zone.circles.length,
    );
    _show();
  }

  /// Где поставить новый круг, чтобы он не лёг на другой.
  LatLng _freePlace(double km) {
    bool isFree(LatLng point) => _zone.circles.every(
      (circle) =>
          zoneKilometers(circle.center, point) > circle.radiusKm + km / 2,
    );
    final chosen = _zone.circles[_selected];
    final places = [
      _map.camera.center,
      for (final bearing in const [90.0, -90.0, 0.0, 180.0])
        const Haversine().offset(
          chosen.center,
          (chosen.radiusKm + km) * 1000,
          bearing,
        ),
    ];
    return places.firstWhere(isFree, orElse: () => places[1]);
  }

  void _remove() {
    final circles = [..._zone.circles]..removeAt(_selected);
    _set(
      _zone.copyWith(circles: circles),
      selected: _selected.clamp(0, circles.isEmpty ? 0 : circles.length - 1),
    );
  }

  Future<void> _pickPlace() async {
    final picked = await openScreen<LatLng>(
      context,
      PointScreen(initial: _zone.circles[_selected].center, zoom: 12),
    );
    if (picked == null || !mounted) return;
    _move(picked);
    _show();
  }

  /// Зона не поместилась на карте: отдаляем так, чтобы видно было всю.
  void _show() {
    final bounds = _zone.onMap.bounds;
    if (bounds.isEmpty) return;
    if (bounds.every(_map.camera.visibleBounds.contains)) return;
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: bounds,
        padding: _fitPadding,
        maxZoom: 14,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final error = _error;
    if (_saved == null) {
      return AppPage(
        title: t('zone.title'),
        children: [
          if (error == null)
            AppLoading(label: t('common.loading'))
          else
            AppEmpty(
              icon: AppIcons.offline,
              title: t.error(error),
              hint: t('error.retryHint'),
              action: AppButton(label: t('common.retry'), onPressed: _load),
            ),
        ],
      );
    }

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askToLeave();
      },
      child: AnnotatedRegion(
        value: AppSystemBars.of(context),
        child: Scaffold(
          body: Column(
            children: [
              _header(),
              Expanded(child: LayoutBuilder(builder: _body)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() => Padding(
    padding: EdgeInsets.only(
      top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
      bottom: AppSpacing.lg,
    ),
    child: AppContent(
      maxWidth: double.infinity,
      child: Row(
        spacing: AppSpacing.lg,
        children: [
          const AppBackButton(),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(context.t('zone.title'), style: context.text.title),
            ),
          ),
        ],
      ),
    ),
  );

  /// На телефоне карта сверху, остальное под ней. На компьютере и на боку
  /// карта слева: по высоте вдвоём им тесно.
  Widget _body(BuildContext context, BoxConstraints constraints) {
    final isWide =
        !AppLayout.of(context).isPhone &&
        constraints.maxWidth > constraints.maxHeight;
    final panel = Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.page),
            child: AppContent(maxWidth: AppWidth.form, child: _panel()),
          ),
        ),
        AppBottomBar(child: _buttons()),
      ],
    );
    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _zoneMap()),
          SizedBox(
            width: AppLayout.of(context).isDesktop ? 420 : 380,
            // Вырез камеры слева остался под картой.
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              child: panel,
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        SizedBox(
          height: (constraints.maxHeight * 0.45).clamp(180.0, 640.0),
          child: _zoneMap(),
        ),
        Expanded(child: panel),
      ],
    );
  }

  Widget _zoneMap() => Stack(
    children: [
      Positioned.fill(child: _circlesMap()),
      Positioned(
        left: MediaQuery.paddingOf(context).left + AppSpacing.page,
        right: AppSpacing.page,
        top: AppSpacing.md,
        child: Align(
          alignment: Alignment.topLeft,
          child: CityButton(
            onPicked: (city) {
              _isCityPicked = true;
              _map.move(city.point, AppMap.startZoom);
            },
          ),
        ),
      ),
    ],
  );

  Widget _circlesMap() {
    final zone = _zone.onMap;
    return AppZoneMap(
      key: _mapKey,
      zone: zone,
      selected: _selected,
      onSelect: (index) => setState(() => _selected = index),
      onMove: _move,
      onResize: (meters) => _resize(meters / 1000),
      onNudge: _nudge,
      onStep: _step,
      onTap: _zone.isEmpty ? _add : null,
      center: session.ownMaster?.point ?? homeCity.start,
      fit: zone.bounds,
      fitPadding: _fitPadding,
      controller: _map,
      label: context.t('zone.title'),
      radiusText: (step) => context.t.kilometers(
        step == 0 ? _zone.circles[_selected].radiusKm : _stepped(step),
      ),
      onAttribution: () => openLink(AppMapTiles.attributionLink),
    );
  }

  Widget _buttons() {
    final t = context.t;
    final main = _zone.isEmpty && !_isDirty
        ? AppButton(label: t('zone.mark'), onPressed: _add)
        : AppButton(
            label: t('common.save'),
            loading: _saving,
            onPressed: _isDirty ? _save : null,
          );
    if (!widget.isOffer) return SizedBox(width: double.infinity, child: main);
    return Row(
      spacing: AppSpacing.md,
      children: [
        Expanded(
          child: AppButton(
            label: t('zone.skip'),
            kind: AppButtonKind.secondary,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        Expanded(child: main),
      ],
    );
  }

  /// Под картой: подсказка или управление кругами.
  Widget _panel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.lg,
    children: [
      if (widget.isOffer) const AppSteps(current: 3, total: 3),
      if (_zone.isEmpty) ..._empty() else ..._controls(),
      ZoneLegend(isStrict: _zone.isStrict),
    ],
  );

  List<Widget> _empty() {
    final t = context.t;
    return [
      Semantics(
        header: true,
        child: Text(t('zone.emptyTitle'), style: context.text.section),
      ),
      Text(t('zone.emptyText'), style: context.text.body),
      Text(t('zone.emptyHint'), style: context.text.caption),
      // Зону убрали, но ещё не сохранили: внизу «Сохранить».
      if (_isDirty)
        AppButton(
          label: t('zone.mark'),
          kind: AppButtonKind.secondary,
          onPressed: _add,
        ),
    ];
  }

  /// Управление выбранным кругом и общие настройки зоны.
  List<Widget> _controls() {
    final t = context.t;
    final circles = _zone.circles;
    final radius = circles[_selected].radiusKm;
    final near = _zone.nearKm;
    String nearText(double km) => km == 0 ? t('zone.off') : t.kilometers(km);
    return [
      Text(t('zone.hint'), style: context.text.caption),
      if (circles.length > 1)
        AppChipRow(
          children: [
            for (var index = 0; index < circles.length; index++)
              AppChip(
                label: t('zone.circle', {'number': index + 1}),
                selected: index == _selected,
                onTap: () {
                  setState(() => _selected = index);
                  _show();
                },
              ),
          ],
        ),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            AppSliderRow(
              label: t('zone.radius'),
              value: nearestStep(_radii, radius),
              max: _radii.length - 1,
              text: (value) => t.kilometers(_radii[value]),
              valueText: t.kilometers(radius),
              onChanged: (value) => _resize(_radii[value]),
              onChangeEnd: _show,
            ),
            Row(
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  child: AppButton(
                    label: t('place.edit'),
                    kind: AppButtonKind.secondary,
                    onPressed: _pickPlace,
                  ),
                ),
                Expanded(
                  child: AppButton(
                    label: t('zone.remove'),
                    kind: AppButtonKind.secondary,
                    onPressed: _remove,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      AppSwitchRow(
        label: t('zone.strict'),
        hint: t('zone.strictHint'),
        value: _zone.isStrict,
        onChanged: _setStrict,
      ),
      if (!_zone.isStrict)
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSliderRow(
                label: t('zone.near'),
                value: nearestStep(_nears, near),
                max: _nears.length - 1,
                text: (value) => nearText(_nears[value]),
                valueText: nearText(near),
                onChanged: (value) =>
                    _set(_zone.copyWith(nearKm: _nears[value])),
                onChangeEnd: _show,
              ),
              Text(t('zone.nearHint'), style: context.text.caption),
            ],
          ),
        ),
      if (circles.length < _limits.circles)
        AppButton(
          label: t('zone.add'),
          kind: AppButtonKind.secondary,
          icon: AppIcons.plus,
          onPressed: _add,
        )
      else
        Text(
          t('zone.enough', {'count': _limits.circles}),
          style: context.text.caption,
        ),
      if (circles.length > 1)
        Align(
          alignment: Alignment.centerLeft,
          child: AppLinkButton(
            label: t('zone.clear'),
            onTap: () => _set(const TravelZone(), selected: 0),
          ),
        ),
    ];
  }
}
