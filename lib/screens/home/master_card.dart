import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';

class MasterCard extends StatelessWidget {
  const MasterCard({super.key, required this.master, required this.onTap});

  final Master master;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final works = t('common.works', {'count': master.worksCount});
    final reviews = t('common.reviews', {'count': master.reviewsCount});

    return AppCard(
      onTap: onTap,
      child: Column(
        spacing: AppSpacing.lg,
        children: [
          AppListRow(
            leading: MasterAvatar(master),
            title: master.name,
            subtitle: '${t(master.trade.labelKey)}, ${master.district}',
            trailing: AppRating(t.rating(master.rating)),
          ),
          Row(
            spacing: AppSpacing.xs,
            children: [
              for (final work in master.works.take(3))
                Expanded(
                  child: AppImage(
                    work.image,
                    height: 100,
                    radius: AppRadius.image,
                  ),
                ),
            ],
          ),
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(child: Text('$works, $reviews', style: AppText.caption)),
              Text(
                t('common.priceFrom', {'price': t.amount(master.priceFrom)}),
                style: AppText.captionStrong,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
