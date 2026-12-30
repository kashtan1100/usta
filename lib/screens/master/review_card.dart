import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/review.dart';
import '../../ui_kit/ui_kit.dart';

class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  review.author ?? t('review.you'),
                  style: AppText.label,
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
