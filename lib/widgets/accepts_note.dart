import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';

/// Клиенту: сколько заявок мастер принимает или что сейчас он их не берёт.
/// Почему не берёт, не говорим.
class AcceptsNote extends StatelessWidget {
  const AcceptsNote(this.master, {super.key});

  final Master master;

  /// Заявок мало, и сказать нечего.
  static bool isEmpty(Master master) =>
      !master.isPaused && master.acceptsOf10 == null;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: master.isPaused
          ? AppStatusLabel(t('master.paused'), tone: AppStatusTone.neutral)
          : Text(
              t('master.accepts', {'count': master.acceptsOf10 ?? 0}),
              style: context.text.caption,
            ),
    );
  }
}
