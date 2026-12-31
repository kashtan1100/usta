import 'dart:math';

import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Короткое сообщение внизу, само исчезает: «Изменения сохранены».
/// Стоит над нижней панелью и не закрывает её кнопку. Остаётся на экране,
/// даже если текущий экран сразу закрыть.
void showAppMessage(BuildContext context, String text) {
  final screen = MediaQuery.sizeOf(context);
  final side = max(AppSpacing.page, (screen.width - AppWidth.form) / 2);
  // Высота AppBottomBar с кнопкой.
  final bar =
      AppSpacing.lg +
      AppSizes.control +
      max(AppSpacing.lg, MediaQuery.paddingOf(context).bottom);

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(side, 0, side, bar + AppSpacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        // Свой context: тему могут сменить, пока сообщение видно.
        content: Builder(
          builder: (context) => Text(
            text,
            style: context.text.body.copyWith(color: context.colors.onInverse),
          ),
        ),
      ),
    );
}
