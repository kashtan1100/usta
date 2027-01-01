import 'package:flutter/material.dart';

import '../../data/session.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/schedule.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/account_actions.dart';
import '../../widgets/live_data.dart';
import '../../widgets/language_chooser.dart';
import '../../widgets/support_card.dart';

/// Доступ закрыт: почему, до какого времени и куда написать. Вместо главной,
/// пока `session.block` не null. Макета нет. Доступ вернули: закроется сама.
class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  @override
  void initState() {
    super.initState();
    // Закрыли посреди работы: остальные экраны больше ничего не могут.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 30),
    load: session.refresh,
    child: ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final t = context.t;
        final block = session.block;
        if (block == null) return const Scaffold();
        final until = block.until;
        return AppPage(
          title: t('blocked.title'),
          gap: AppSpacing.xl,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.sm,
                children: [
                  Text(
                    until == null
                        ? t('blocked.forever')
                        : t('blocked.until', {'time': _time(t, until)}),
                    style: context.text.section,
                  ),
                  Text(t('blocked.reason'), style: context.text.small),
                  Text(block.reason, style: context.text.body),
                ],
              ),
            ),
            Text(t('blocked.hint'), style: context.text.body),
            const SupportCard(),
            const LanguageChooser(),
            const AccountActions(canChangeRole: false),
          ],
        );
      },
    ),
  );

  /// «5 января, 14:20». Год, если он другой: закрывают и надолго.
  static String _time(Translations t, DateTime until) => [
    t.date(toTashkent(until), now: toTashkent(DateTime.now())),
    t.tashkentTime(until),
  ].join(', ');
}
