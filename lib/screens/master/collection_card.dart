import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';

/// Коллекция мастера: обложка, название и сколько работ.
class CollectionCard extends StatelessWidget {
  const CollectionCard({
    super.key,
    required this.collection,
    required this.onTap,
  });

  final WorkCollection collection;
  final VoidCallback onTap;

  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final large = collection.images.first;
    // У нового мастера в коллекции может быть всего одно или два фото.
    final small = collection.images.skip(1).take(2).toList();

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // 84 как в макете, на широкой карточке картинки выше.
              final height = (constraints.maxWidth * 0.45).clamp(84.0, 180.0);
              return Row(
                spacing: _gap,
                children: [
                  Expanded(
                    flex: 2,
                    child: AppImage(
                      large,
                      height: height,
                      radius: AppRadius.image,
                    ),
                  ),
                  if (small.isNotEmpty)
                    Expanded(
                      child: Column(
                        spacing: _gap,
                        children: [
                          for (final image in small)
                            AppImage(
                              image,
                              height: small.length == 1
                                  ? height
                                  : (height - _gap) / 2,
                              radius: AppRadius.small,
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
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
                  style: context.text.label,
                ),
                Text(
                  context.t('common.works', {'count': collection.worksCount}),
                  style: context.text.small,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
