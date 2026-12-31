import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';

/// Рейтинг мастера и из чего он сложился: работы, приходы, опоздания, неявки.
/// Одинаковый у клиента на странице мастера и у мастера в кабинете.
class RatingSummary extends StatelessWidget {
  const RatingSummary(this.master, {super.key});

  final Master master;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final rating = master.rating;
    final stats = master.stats;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          if (rating == null)
            Text(t('rating.empty'), style: context.text.body)
          else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              children: [
                const AppIcon(AppIcons.star, size: 28),
                Text(t.rating(rating), style: context.text.display),
                Text(
                  t('common.reviews', {'count': master.reviewsCount}),
                  style: context.text.caption,
                ),
              ],
            ),
          if (!stats.isEmpty)
            AppGrid(
              minItemWidth: 130,
              minColumns: 2,
              rowGap: AppSpacing.lg,
              children: [
                for (final (key, count) in [
                  ('rating.done', stats.done),
                  ('rating.onTimeCount', stats.onTime),
                  ('rating.lateCount', stats.late),
                  ('rating.noShowCount', stats.noShow),
                ])
                  AppStat(value: '$count', label: t.word(key, count)),
              ],
            ),
          if (stats.noAnswer > 0)
            Text(
              t('rating.noAnswerCount', {'count': stats.noAnswer}),
              style: context.text.body,
            ),
          if (stats.openDisputes > 0)
            Text(
              t('rating.disputesCount', {'count': stats.openDisputes}),
              style: context.text.body,
            ),
          Text(t('rating.how'), style: context.text.caption),
        ],
      ),
    );
  }
}
