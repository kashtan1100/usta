import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';

/// Фото «До» и «После» рядом. Если фото «До» нет, только результат.
class WorkPhotos extends StatelessWidget {
  const WorkPhotos({super.key, required this.work, required this.height});

  final Work work;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final before = work.before;
    if (before == null) return AppImage(work.image, height: height, radius: 0);

    return ColoredBox(
      color: context.colors.surface,
      child: Row(
        spacing: AppSpacing.xxs,
        children: [
          Expanded(child: _photo(before, AppPhotoLabel(t('common.before')))),
          Expanded(
            flex: 2,
            child: _photo(
              work.image,
              AppPhotoLabel(t('common.after'), accent: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _photo(String image, Widget label) => Stack(
    children: [
      AppImage(image, height: height, radius: 0),
      Positioned(left: AppSpacing.lg, bottom: AppSpacing.lg, child: label),
    ],
  );
}
