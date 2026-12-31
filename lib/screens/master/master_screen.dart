import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/catalog.dart';
import '../../data/session.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/cover_scroll_view.dart';
import '../../widgets/photo_cover.dart';
import '../../widgets/rating_summary.dart';
import '../../widgets/review_card.dart';
import '../order/order_screen.dart';
import '../reviews/reviews_screen.dart';
import 'collection_card.dart';
import 'master_summary.dart';
import 'works_section.dart';
import 'zone_section.dart';

/// Страница мастера.
///
/// На телефоне и планшете всё одной колонкой, кнопка заявки внизу.
/// На компьютере слева карточка мастера с кнопками, справа его работы.
class MasterScreen extends StatelessWidget {
  const MasterScreen({super.key, required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: catalog,
    builder: (context, _) => _MasterPage(master: currentMaster(master)),
  );
}

class _MasterPage extends StatelessWidget {
  const _MasterPage({required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) {
    final isDesktop = AppLayout.of(context).isDesktop;
    final requestButton = AppButton(
      label: context.t('master.request'),
      onPressed: session.isOwn(master)
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrderScreen(master: master),
              ),
            ),
    );

    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: isDesktop
            ? SingleChildScrollView(child: _desktop(context, requestButton))
            : _phone(context),
        bottomNavigationBar: isDesktop
            ? null
            : AppBottomBar(child: requestButton),
      ),
    );
  }

  Widget _phone(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // Пропорции обложки из макета, но не больше 40% высоты экрана.
    final coverHeight = min(
      screen.width * 240 / 390,
      max(160.0, screen.height * 0.4),
    );
    return CoverScrollView(
      coverHeight: coverHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhotoCover(
            master: master,
            buttonsTop: MediaQuery.paddingOf(context).top + AppSpacing.sm,
            child: AppImage(master.cover, height: coverHeight, radius: 0),
          ),
          ColoredBox(
            color: context.colors.surface,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: AppContent(child: MasterSummary(master: master)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: AppContent(child: _MasterDetails(master: master)),
          ),
        ],
      ),
    );
  }

  Widget _desktop(BuildContext context, Widget requestButton) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: AppContent(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 24,
          children: [
            SizedBox(
              width: 360,
              child: AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PhotoCover(
                      master: master,
                      buttonsTop: AppSpacing.page,
                      child: AppImage(master.cover, height: 220, radius: 0),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.md,
                        children: [
                          MasterSummary(master: master),
                          requestButton,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: _MasterDetails(master: master)),
          ],
        ),
      ),
    );
  }
}

/// Коллекции, зона, работы, рейтинг и отзывы.
class _MasterDetails extends StatelessWidget {
  const _MasterDetails({required this.master});

  final Master master;

  /// Остальные откроет «Все».
  static const _reviewsShown = 3;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      spacing: AppSpacing.section,
      children: [
        if (master.collections.isNotEmpty)
          AppSection(
            title: t('master.collections'),
            child: AppGrid(
              minItemWidth: 300,
              minColumns: 2,
              children: [
                for (final collection in master.collections)
                  CollectionCard(collection: collection),
              ],
            ),
          ),
        if (master.zone.isNotEmpty) ZoneSection(master: master),
        WorksSection(master: master),
        AppSection(title: t('filters.rating'), child: RatingSummary(master)),
        if (master.reviews.isNotEmpty)
          AppSection(
            title: t('master.reviews'),
            actionLabel: t('master.allReviews', {'count': master.reviewsCount}),
            onAction: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ReviewsScreen(master: master),
              ),
            ),
            child: Column(
              spacing: AppSpacing.lg,
              children: [
                for (final review in master.reviews.take(_reviewsShown))
                  ReviewCard(review: review),
              ],
            ),
          ),
      ],
    );
  }
}
