import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/review.dart';
import '../models/schedule.dart';
import '../ui_kit/ui_kit.dart';
import 'master_avatar.dart';

/// Отзыв: кто, когда, сколько звёзд и что написал.
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final at = review.at;
    final author = switch (review.author) {
      null => t('review.you'),
      '' => t('booking.client'),
      final name => name,
    };
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            spacing: AppSpacing.lg,
            children: [
              MasterAvatar.person(
                name: author,
                avatar: review.avatar,
                size: 44,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(author, style: context.text.label),
                    if (at != null)
                      Text(
                        t.date(toTashkent(at), now: toTashkent(DateTime.now())),
                        style: context.text.small,
                      ),
                  ],
                ),
              ),
              AppStars(review.stars),
            ],
          ),
          if (review.isPaid)
            Align(
              alignment: Alignment.centerLeft,
              child: AppStatusLabel(
                t(review.isLarge ? 'money.byUstaLarge' : 'money.byUsta'),
                tone: AppStatusTone.good,
              ),
            ),
          if (review.tags.isNotEmpty)
            Text(
              review.tags.map((tag) => t(tag.labelKey)).join(', '),
              style: context.text.caption,
            ),
          if (review.text.isNotEmpty)
            Text(review.text, style: context.text.body),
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
