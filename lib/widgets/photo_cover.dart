import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Фото вверху экрана с кнопками «Назад», «В избранное» и «Поделиться».
class PhotoCover extends StatelessWidget {
  const PhotoCover({super.key, required this.child, required this.buttonsTop});

  /// Обычно `AppImage` с radius: 0.
  final Widget child;

  /// Отступ кнопок сверху, на телефоне с учётом выреза камеры.
  final double buttonsTop;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Stack(
      children: [
        child,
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
