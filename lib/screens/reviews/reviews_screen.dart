import 'package:flutter/material.dart';

import '../../data/paged.dart';
import '../../data/reviews.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../models/review.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/review_card.dart';

/// Все отзывы мастера и сколько каких оценок. Макета нет.
/// Нажатие на строку с оценкой оставляет только такие отзывы.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key, required this.master});

  final Master master;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  int? _stars;
  Map<int, int> _counts = const {};

  late final _reviews = PagedList<Review>(
    (before) => loadReviews(
      widget.master.id,
      stars: _stars,
      before: before,
      onCounts: (counts) {
        if (mounted) setState(() => _counts = counts);
      },
    ),
  );

  @override
  void dispose() {
    _reviews.dispose();
    super.dispose();
  }

  void _filter(int? stars) {
    setState(() => _stars = stars);
    _reviews.restart();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('master.reviews'),
      gap: AppSpacing.lg,
      children: [
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: AppRatingBars(
            counts: _counts,
            selected: _stars,
            onChanged: _filter,
            label: (stars) => t('rating.starsFilter', {'count': stars}),
          ),
        ),
        PagedView(
          list: _reviews,
          itemBuilder: (review) => ReviewCard(review: review),
          minItemWidth: AppWidth.form,
          empty: AppEmpty(
            icon: AppIcons.star,
            title: t('history.empty'),
            hint: t('rating.empty'),
          ),
        ),
      ],
    );
  }
}
