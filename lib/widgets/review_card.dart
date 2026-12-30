import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/review.dart';
import '../models/schedule.dart';
import '../ui_kit/ui_kit.dart';

/// Отзыв: кто, когда, сколько звёзд и что написал.
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final at = review.at;
    final author = review.author ?? t('review.you');
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      author.isEmpty ? t('booking.client') : author,
                      style: AppText.label,
                    ),
                    if (at != null)
                      Text(
                        t.date(toTashkent(at), now: toTashkent(DateTime.now())),
                        style: AppText.small,
                      ),
                  ],
                ),
              ),
              AppStars(review.stars),
            ],
          ),
          if (review.tags.isNotEmpty)
            Text(
              review.tags.map((tag) => t(tag.labelKey)).join(', '),
              style: AppText.caption,
            ),
          if (review.text.isNotEmpty) Text(review.text, style: AppText.body),
          if (review.photos.isNotEmpty)
            Semantics(
              image: true,
              label: t('review.resultPhoto'),
              child: AppGrid(
                minItemWidth: 110,
                minColumns: 3,
                gap: AppSpacing.sm,
                rowGap: AppSpacing.sm,
                children: [
                  for (final photo in review.photos)
                    AppImage(photo, height: 108, radius: AppRadius.image),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
