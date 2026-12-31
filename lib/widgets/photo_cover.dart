import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';
import 'favorite_button.dart';

/// Фото вверху экрана с кнопками «Назад», «В избранное» и «Поделиться».
class PhotoCover extends StatelessWidget {
  const PhotoCover({
    super.key,
    required this.child,
    required this.master,
    required this.buttonsTop,
  });

  /// Обычно `AppImage` с radius: 0.
  final Widget child;

  /// Кого добавит сердечко: на странице работы её автора.
  final Master master;

  /// Отступ кнопок сверху, на телефоне с учётом выреза камеры.
  final double buttonsTop;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Stack(
      children: [
        AnnotatedRegion(value: AppSystemBars.photo(context), child: child),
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
                FavoriteButton(master),
                // TODO: «Поделиться» пока без действия.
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
