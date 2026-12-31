import 'dart:math';

import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Короткое сообщение внизу, само исчезает: «Изменения сохранены».
/// Стоит над нижней панелью и не закрывает её кнопку. Остаётся на экране,
/// даже если текущий экран сразу закрыть.
/// [buttonRows]: сколько строк кнопок в нижней панели.
void showAppMessage(BuildContext context, String text, {int buttonRows = 1}) {
  final screen = MediaQuery.sizeOf(context);
  final side = max(AppSpacing.page, (screen.width - AppWidth.form) / 2);
  // Высота AppBottomBar с кнопками.
  final bar =
      AppSpacing.lg +
      AppSizes.control * buttonRows +
      AppSpacing.md * (buttonRows - 1) +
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
