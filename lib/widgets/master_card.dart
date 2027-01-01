import 'package:flutter/material.dart';

import '../data/places.dart';
import '../data/session.dart';
import '../l10n/formats.dart';
import '../l10n/master_labels.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../models/nearby.dart';
import '../models/work.dart';
import '../ui_kit/ui_kit.dart';
import 'accepts_note.dart';
import 'favorite_button.dart';
import 'master_avatar.dart';
import 'zone_note.dart';

/// Карточка мастера в каталоге, в поиске и в избранном. Расстояние видно,
/// если выбрано место и мастер отметил себя на карте.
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
      child: ZoneNote(
        master,
        child: Column(
          spacing: AppSpacing.lg,
          children: [
            AppListRow(
              leading: MasterAvatar(master),
              title: master.name,
              subtitle: t.masterInfo(master),
              trailing: _Trailing(master),
            ),
            if (photos.isNotEmpty)
              Stack(
                children: [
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
                  Positioned(
                    right: AppSpacing.xs,
                    top: AppSpacing.xs,
                    child: FavoriteButton(master),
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
                    style: context.text.caption,
                  ),
                ),
                Text(
                  t('common.priceFrom', {'price': t.amount(master.priceFrom)}),
                  style: context.text.captionStrong,
                ),
              ],
            ),
            if (!AcceptsNote.isEmpty(master)) AcceptsNote(master),
          ],
        ),
      ),
    );
  }
}

/// Рейтинг, под ним расстояние до выбранного места.
class _Trailing extends StatelessWidget {
  const _Trailing(this.master);

  final Master master;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: places,
    builder: (context, _) {
      final t = context.t;
      final rating = master.rating;
      final distance = session.isOwn(master)
          ? null
          : masterDistance(master, places.current?.point);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (rating != null) AppRating(t.rating(rating)),
          if (distance != null)
            Text(t.distance(distance), style: context.text.caption),
        ],
      );
    },
  );
}
