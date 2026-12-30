import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import 'collection_card.dart';
import 'master_cover.dart';
import 'master_summary.dart';
import 'review_card.dart';
import 'works_section.dart';

class MasterScreen extends StatelessWidget {
  const MasterScreen({super.key, required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MasterCover(image: master.cover),
              MasterSummary(master: master),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                  vertical: 24,
                ),
                child: Column(
                  spacing: AppSpacing.section,
                  children: [
                    AppSection(
                      title: t('master.collections'),
                      child: AppTwoColumns(
                        children: [
                          for (final collection in master.collections)
                            CollectionCard(collection: collection),
                        ],
                      ),
                    ),
                    WorksSection(works: master.works),
                    AppSection(
                      title: t('master.reviews'),
                      actionLabel: t('master.allReviews', {
                        'count': master.reviewsCount,
                      }),
                      // TODO: добавить onAction, когда появится список отзывов.
                      child: Column(
                        spacing: AppSpacing.lg,
                        children: [
                          for (final review in master.reviews)
                            ReviewCard(review: review),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: AppBottomBar(
          child: AppButton(
            label: t('master.request'),
            // TODO: заявка мастеру (Order.html).
            onPressed: () {},
          ),
        ),
      ),
    );
  }
}
