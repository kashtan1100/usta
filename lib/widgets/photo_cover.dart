import 'package:flutter/material.dart';

import '../models/master.dart';
import '../models/work.dart';
import '../ui_kit/ui_kit.dart';
import 'favorite_button.dart';
import 'share_button.dart';

/// Фото вверху экрана с кнопками «Назад», «В избранное» и «Поделиться».
class PhotoCover extends StatelessWidget {
  const PhotoCover({
    super.key,
    required this.child,
    required this.master,
    required this.buttonsTop,
    this.work,
  });

  /// Обычно `AppImage` с radius: 0.
  final Widget child;

  /// Кого добавит сердечко: на странице работы её автора.
  final Master master;

  /// Чем поделиться, если это страница работы, а не мастера.
  final Work? work;

  /// Отступ кнопок сверху, на телефоне с учётом выреза камеры.
  final double buttonsTop;

  @override
  Widget build(BuildContext context) {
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
                ShareButton(master, work: work),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
