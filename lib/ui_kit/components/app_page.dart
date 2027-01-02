import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_system_bars.dart';
import 'app_bottom_bar.dart';
import 'app_content.dart';
import 'app_page_header.dart';

/// Готовый каркас экрана: «Назад», заголовок, прокрутка, кнопка внизу.
/// С него начинать фильтры, анкету, заявку, отзыв и похожие экраны.
/// На большом экране содержимое стоит по центру и не растягивается.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    required this.children,
    this.bottom,
    this.gap = AppSpacing.section,
    this.maxWidth = AppWidth.form,
  });

  final String title;

  /// Разделы экрана, между ними [gap].
  final List<Widget> children;

  /// Обычно `AppButton`.
  final Widget? bottom;
  final double gap;

  /// Шире формы, если на компьютере содержимое стоит в две колонки.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final bottom = this.bottom;
    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: Column(
          children: [
            AppPageHeader(title, maxWidth: maxWidth),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: 24),
                child: AppContent(
                  maxWidth: maxWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: children,
                  ),
                ),
              ),
            ),
            // Не bottomNavigationBar: его закрывает клавиатура.
            if (bottom != null) AppBottomBar(child: bottom),
          ],
        ),
      ),
    );
  }
}
