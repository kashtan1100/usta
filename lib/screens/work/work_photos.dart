import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';

/// Все фото работы, их листают. Первым «До» и «После» рядом, а если фото
/// «До» нет, только результат. Дальше остальные.
class WorkPhotos extends StatelessWidget {
  const WorkPhotos({
    super.key,
    required this.work,
    required this.height,
    required this.index,
    required this.onChanged,
  });

  final Work work;
  final double height;

  /// Какое показать: 0 это результат, 1 первое из `work.morePhotos`.
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => AppGallery(
    height: height,
    index: index,
    onChanged: onChanged,
    children: [
      _result(context),
      for (final photo in work.morePhotos)
        AppImage(photo, height: height, radius: 0),
    ],
  );

  Widget _result(BuildContext context) {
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
