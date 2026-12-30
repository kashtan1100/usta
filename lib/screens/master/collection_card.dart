import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';

class CollectionCard extends StatelessWidget {
  const CollectionCard({super.key, required this.collection});

  final WorkCollection collection;

  @override
  Widget build(BuildContext context) {
    final [large, ...small] = collection.images;

    return AppCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 4,
            children: [
              Expanded(
                flex: 2,
                child: AppImage(large, height: 84, radius: AppRadius.image),
              ),
              Expanded(
                child: Column(
                  spacing: 4,
                  children: [
                    for (final image in small.take(2))
                      AppImage(image, height: 40, radius: AppRadius.small),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  collection.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label,
                ),
                Text(
                  context.t('common.works', {'count': collection.worksCount}),
                  style: AppText.small,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
