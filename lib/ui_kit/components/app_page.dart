import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_bottom_bar.dart';
import 'app_content.dart';
import 'app_icon_button.dart';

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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
                bottom: AppSpacing.lg,
              ),
              child: AppContent(
                maxWidth: maxWidth,
                child: Row(
                  spacing: AppSpacing.lg,
                  children: [
                    if (Navigator.of(context).canPop()) const AppBackButton(),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(title, style: AppText.title),
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
