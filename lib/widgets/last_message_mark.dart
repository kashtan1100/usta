import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Справа в списке переписок: когда писали и сколько не прочитано.
class LastMessageMark extends StatelessWidget {
  const LastMessageMark({super.key, required this.time, required this.unread});

  final DateTime time;
  final int unread;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: AppSpacing.xxs,
    children: [
      Text(
        context.t.shortDate(time, now: DateTime.now()),
        style: context.text.small,
      ),
      if (unread > 0)
        UnreadBadge(unread)
      else
        // Место под кружок, чтобы строки были одной высоты.
        const SizedBox(height: 24),
    ],
  );
}

/// Сколько не прочитано, вслух словами: «3 непрочитанных».
class UnreadBadge extends StatelessWidget {
  const UnreadBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.t('chats.unread', {'count': count}),
    excludeSemantics: true,
    child: AppCountBadge(count),
  );
}
