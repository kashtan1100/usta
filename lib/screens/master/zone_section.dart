import 'package:flutter/material.dart';

import '../../data/links.dart';
import '../../data/places.dart';
import '../../data/session.dart';
import '../../l10n/translations.dart';
import '../../l10n/zone_labels.dart';
import '../../models/master.dart';
import '../../models/travel_zone.dart';
import '../../ui_kit/ui_kit.dart';
import '../place/places_screen.dart';

/// «Куда выезжает»: зона мастера и выбранное место клиента на ней.
/// Ставить, только если зона у мастера есть.
class ZoneSection extends StatelessWidget {
  const ZoneSection({super.key, required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([places, session]),
    builder: (context, _) {
      final t = context.t;
      final isOwn = session.isOwn(master);
      final place = isOwn ? null : places.current;
      final point = place?.point;
      final zone = master.zone.onMap;
      return AppSection(
        title: t('master.zone'),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 220,
                child: AppMap(
                  center: master.zone.circles.first.center,
                  label: t('master.zone'),
                  zone: zone,
                  fit: [...zone.bounds, ?point],
                  fitPadding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
                  interactive: false,
                  markers: [if (point != null) AppMapMarker.pin(point)],
                  onAttribution: () => openLink(AppMapTiles.attributionLink),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.card),
                child: isOwn
                    ? Text(t.zoneSummary(master.zone), style: context.text.body)
                    : _Answer(
                        level: point == null
                            ? null
                            : master.zone.levelAt(point),
                        place: place?.label,
                        isStrict: master.zone.isStrict,
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Приедет ли к выбранному месту. [level] null: места или точки пока нет.
class _Answer extends StatelessWidget {
  const _Answer({
    required this.level,
    required this.place,
    required this.isStrict,
  });

  final TravelLevel? level;
  final String? place;
  final bool isStrict;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final level = this.level;
    final tone = switch (level) {
      TravelLevel.inside => AppZoneTone.inside,
      TravelLevel.near => AppZoneTone.near,
      TravelLevel.outside => AppZoneTone.outside,
      _ => null,
    };
    final key = switch (tone) {
      AppZoneTone.outside when isStrict => 'master.refusedZone',
      final tone? => 'master.${tone.name}Zone',
      null => place == null ? 'master.zoneNoPlace' : 'master.zoneNoPoint',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (isStrict) Text(t('master.onlyZone'), style: context.text.label),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.md,
          children: [
            if (tone != null) AppZoneMark(tone),
            Expanded(
              child: Text(
                t(key, {'place': place ?? ''}),
                style: context.text.body,
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppLinkButton(
            label: t(place == null ? 'place.choose' : 'order.changePlace'),
            onTap: () => openPlaces(context),
          ),
        ),
      ],
    );
  }
}
