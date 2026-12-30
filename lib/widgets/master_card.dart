import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/master_labels.dart';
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
  final VoidCallback? onTap;

  static const _photos = 3;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final rating = master.rating;
    // У нового мастера работ и отзывов ещё нет, нули не показываем.
    final counts = [
      if (master.worksCount > 0)
        t('common.works', {'count': master.worksCount}),
      if (master.reviewsCount > 0)
        t('common.reviews', {'count': master.reviewsCount}),
    ].join(', ');
    final similar = similarWorks;
    final photos = {...?similar, ...master.works}.take(_photos).toList();

    return AppCard(
      onTap: onTap,
      child: Column(
        spacing: AppSpacing.lg,
        children: [
          AppListRow(
            leading: MasterAvatar(master),
            title: master.name,
            subtitle: t.masterInfo(master),
            trailing: rating == null ? null : AppRating(t.rating(rating)),
          ),
          if (photos.isNotEmpty)
            Row(
              spacing: AppSpacing.xs,
              children: [
                // Если работ меньше трёх, место справа остаётся пустым:
                // растянутое фото обрезалось бы почти целиком.
                for (var i = 0; i < _photos; i++)
                  Expanded(
                    child: i < photos.length
                        ? AppImage(
                            photos[i].image,
                            height: 100,
                            radius: AppRadius.image,
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Text(
                  similar == null
                      ? counts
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
