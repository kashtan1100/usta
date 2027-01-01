import 'package:flutter/material.dart';

import '../data/money.dart';
import '../l10n/reliability_labels.dart';
import '../l10n/translations.dart';
import '../screens/reliability/reliability_screen.dart';
import '../ui_kit/ui_kit.dart';
import 'live_data.dart';

/// Уровень надёжности мастера и сколько осталось до ограничения. Нажатие
/// открывает объяснение. Обновляется сама.
class ReliabilityCard extends StatelessWidget {
  const ReliabilityCard({super.key});

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 30),
    load: reliability.load,
    child: ListenableBuilder(
      listenable: reliability,
      builder: (context, _) {
        final t = context.t;
        final value = reliability.value;
        return AppCard(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ReliabilityScreen()),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              AppListRow(
                leading: AppIcon(
                  AppIcons.check,
                  color: context.colors.textSecondary,
                ),
                title: t('reliability.title'),
                subtitle: value == null
                    ? t('reliability.hint')
                    : t.reliabilitySummary(value),
                trailing: AppIcon(
                  AppIcons.next,
                  size: 20,
                  color: context.colors.textSecondary,
                ),
              ),
              if (value != null)
                AppStatusLabel(
                  t.reliabilityLevel(value.level),
                  tone: value.level.tone,
                ),
            ],
          ),
        );
      },
    ),
  );
}
