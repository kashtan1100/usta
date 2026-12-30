import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

class MasterCover extends StatelessWidget {
  const MasterCover({
    super.key,
    required this.image,
    required this.height,
    required this.buttonsTop,
  });

  final String image;
  final double height;

  /// Отступ кнопок сверху, на телефоне с учётом выреза камеры.
  final double buttonsTop;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Stack(
      children: [
        AppImage(image, height: height, radius: 0),
        Positioned(
          left: 0,
          right: 0,
          top: buttonsTop,
          child: AppContent(
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                const AppBackButton(),
                const Spacer(),
                // TODO: избранное и «Поделиться» пока без действия.
                AppIconButton(
                  icon: AppIcons.heart,
                  label: t('master.addFavorite'),
                  onPressed: () {},
                ),
                AppIconButton(
                  icon: AppIcons.share,
                  label: t('common.share'),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
