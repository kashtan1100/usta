import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/work.dart';
import '../ui_kit/ui_kit.dart';

/// Карточка работы: фото, название, срок и цена.
class WorkCard extends StatelessWidget {
  const WorkCard({
    super.key,
    required this.work,
    required this.onTap,
    this.photoHeight = 176,
  });

  final Work work;
  final VoidCallback onTap;
  final double photoHeight;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final price = t('common.price', {'price': t.amount(work.price)});
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppImage(work.image, height: photoHeight),
            const SizedBox(height: AppSpacing.sm),
            Text(work.title, style: context.text.label),
            Text('${t.term(work.term)}, $price', style: context.text.caption),
          ],
        ),
      ),
    );
  }
}
