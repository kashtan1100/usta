import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../data/city.dart';
import '../../data/links.dart';
import '../../data/places.dart';
import '../../l10n/translations.dart';
import '../../l10n/zone_labels.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/master_row.dart';

/// Найденные мастера на карте. Нажали на аватар: внизу появляется карточка,
/// а на карте его зона.
///
/// Точки мастеров округлены до километра, поэтому у соседей они могут
/// совпасть: тогда на аватаре число, а карточек внизу несколько.
class MastersMap extends StatefulWidget {
  const MastersMap({super.key, required this.masters, required this.onOpen});

  final List<Master> masters;
  final ValueChanged<Master> onOpen;

  @override
  State<MastersMap> createState() => _MastersMapState();
}

class _MastersMapState extends State<MastersMap> {
  LatLng? _selected;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final groups = <LatLng, List<Master>>{};
    for (final master in widget.masters) {
      final point = master.point;
      if (point != null) (groups[point] ??= []).add(master);
    }
    final home = places.current?.point;
    final selected = groups[_selected];
    final missing = widget.masters.where((m) => m.point == null).length;
    return LayoutBuilder(
      builder: (context, constraints) {
        // На телефоне на боку и с крупным шрифтом подсказка закрыла бы карту.
        final text = MediaQuery.textScalerOf(context);
        final showHint = constraints.maxHeight >= text.scale(360);
        return Stack(
          children: [
            Positioned.fill(
              child: AppMap(
                center: home ?? groups.keys.firstOrNull ?? homeCity.start,
                zoom: AppMap.startZoom,
                fit: [...groups.keys, ?home],
                fitPadding: EdgeInsets.fromLTRB(
                  56,
                  56,
                  72,
                  showHint ? text.scale(150) : 56,
                ),
                label: t('search.map'),
                // Зоны нескольких соседей не различить.
                zone: selected?.length == 1 ? selected!.first.zone.onMap : null,
                onTap: (_) => setState(() => _selected = null),
                onAttribution: () => openLink(AppMapTiles.attributionLink),
                markers: [
                  if (home != null) AppMapMarker.pin(home),
                  for (final MapEntry(key: point, value: masters)
                      in groups.entries)
                    AppMapMarker(
                      point: point,
                      size: 56,
                      child: _Marker(
                        masters: masters,
                        selected: point == _selected,
                        onTap: () => setState(() => _selected = point),
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: AppSizes.touch,
              child: AppContent(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 400,
                      // Карта важнее: длинный список прокручивается.
                      maxHeight: constraints.maxHeight * 0.6,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.sm,
                        children: [
                          if (selected == null) ...[
                            if (showHint)
                              AppCard(
                                child: Text(
                                  missing == 0
                                      ? t('search.mapHint')
                                      : t('search.notOnMap', {
                                          'count': missing,
                                        }),
                                  style: context.text.caption,
                                ),
                              ),
                          ] else
                            for (final master in selected)
                              MasterRow(
                                master,
                                onTap: () => widget.onOpen(master),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Мастер на карте.
class _Marker extends StatelessWidget {
  const _Marker({
    required this.masters,
    required this.selected,
    required this.onTap,
  });

  final List<Master> masters;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: masters.map((master) => master.name).join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: selected
                    ? context.colors.primary
                    : context.colors.surface,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: MasterAvatar(masters.first, size: selected ? 48 : 42),
            ),
            if (masters.length > 1)
              Positioned(
                right: -4,
                top: -6,
                child: AppCountBadge(masters.length),
              ),
          ],
        ),
      ),
    );
  }
}
