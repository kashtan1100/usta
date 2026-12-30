import 'package:flutter/material.dart';

import '../../models/review.dart';
import '../../ui_kit/ui_kit.dart';

class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              Expanded(child: Text(review.author, style: AppText.label)),
              AppStars(review.stars),
            ],
          ),
          Text(review.text, style: AppText.body),
        ],
      ),
    );
  }
}
