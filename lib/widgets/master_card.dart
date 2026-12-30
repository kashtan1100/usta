import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../models/work.dart';
import '../ui_kit/ui_kit.dart';
import 'master_avatar.dart';

/// Карточка мастера в каталоге и в поиске.
class MasterCard extends StatelessWidget {
  const MasterCard({
    super.key,
    required this.master,
    required this.onTap,
    this.similarWorks,
  });

  final Master master;

  /// Работы, подходящие под запрос. Их фото показываются первыми.
  final List<Work>? similarWorks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final works = t('common.works', {'count': master.worksCount});
    final reviews = t('common.reviews', {'count': master.reviewsCount});
    final similar = similarWorks;
    final photos = {...?similar, ...master.works}.take(3);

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
              for (final work in photos)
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
              Expanded(
                child: Text(
                  similar == null
                      ? '$works, $reviews'
                      : t('search.similar', {'count': similar.length}),
                  style: AppText.caption,
                ),
              ),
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
