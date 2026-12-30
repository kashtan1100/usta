import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';

/// Имя, показатели, описание и кнопки связи.
class MasterSummary extends StatelessWidget {
  const MasterSummary({super.key, required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final rating = master.rating;
    final experience = t.masterExperience(master);
    final stats = [
      if (rating != null)
        AppStat(
          value: t.rating(rating),
          label: t('common.reviews', {'count': master.reviewsCount}),
        ),
      AppStat(
        value: '${master.worksCount}',
        label: t.word('common.works', master.worksCount),
      ),
      if (experience != null)
        AppStat(value: experience, label: t('master.experience')),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Row(
          spacing: 14,
          children: [
            MasterAvatar(master, size: 68),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(master.name, style: AppText.title),
                  Text(
                    t.masterInfo(master),
                    style: AppText.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [for (final stat in stats) Expanded(child: stat)],
        ),
        if (master.about.isNotEmpty) Text(master.about, style: AppText.body),
        Row(
          spacing: AppSpacing.md,
          children: [
            // TODO: звонок и чат пока без действия.
            Expanded(
              child: AppButton(
                kind: AppButtonKind.secondary,
                icon: AppIcons.phone,
                label: t('master.call'),
                onPressed: () {},
              ),
            ),
            Expanded(
              child: AppButton(
                kind: AppButtonKind.secondary,
                icon: AppIcons.chat,
                label: t('master.message'),
                onPressed: () {},
              ),
            ),
          ],
        ),
      ],
    );
  }
}
