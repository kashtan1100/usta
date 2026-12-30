import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_bottom_bar.dart';
import 'app_icon_button.dart';

/// Готовый каркас экрана: «Назад», заголовок, прокрутка, кнопка внизу.
/// С него начинать фильтры, анкету, заявку, отзыв и похожие экраны.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    required this.children,
    this.bottom,
    this.gap = AppSpacing.section,
  });

  final String title;

  /// Разделы экрана, между ними [gap].
  final List<Widget> children;

  /// Обычно `AppButton`.
  final Widget? bottom;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final bottom = this.bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page,
                MediaQuery.paddingOf(context).top + AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.lg,
              ),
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
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.sm,
                  AppSpacing.page,
                  24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: children,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: bottom == null
            ? null
            : AppBottomBar(child: bottom),
      ),
    );
  }
}
