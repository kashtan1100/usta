import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Что значат цвета на карте и что будет с заявкой оттуда.
class ZoneLegend extends StatelessWidget {
  const ZoneLegend({super.key, this.isStrict = false});

  /// Мастер выбрал «Только мой район»: пояса нет, и дальше заявок тоже.
  final bool isStrict;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          Semantics(
            header: true,
            child: Text(t('zone.legend'), style: context.text.name),
          ),
          for (final tone in AppZoneTone.values)
            if (!isStrict || tone != AppZoneTone.near)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.lg,
                children: [
                  AppZoneMark(tone),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('zone.${tone.name}Title'),
                          style: context.text.label,
                        ),
                        Text(
                          t(
                            isStrict && tone == AppZoneTone.outside
                                ? 'zone.strictText'
                                : 'zone.${tone.name}Text',
                          ),
                          style: context.text.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}
