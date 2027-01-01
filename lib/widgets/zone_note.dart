import 'package:flutter/material.dart';

import '../data/places.dart';
import '../data/session.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';

/// Мастер работает только в своём районе: едет ли он к выбранному месту.
/// Показывает [child], а под ним пояснение, если оно нужно.
class ZoneNote extends StatelessWidget {
  const ZoneNote(this.master, {super.key, required this.child});

  final Master master;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!master.zone.isStrict) return child;
    return ListenableBuilder(
      listenable: Listenable.merge([places, session]),
      builder: (context, _) {
        final point = session.isOwn(master) ? null : places.current?.point;
        final refuses = master.zone.refuses(point);
        // Место в его районе: говорить не о чем.
        if (point != null && !refuses) return child;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            child,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                AppZoneMark(refuses ? AppZoneTone.outside : AppZoneTone.inside),
                Expanded(
                  child: Text(
                    context.t(refuses ? 'master.notToYou' : 'master.onlyZone'),
                    style: context.text.caption,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
