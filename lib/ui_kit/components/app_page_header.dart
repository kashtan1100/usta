import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_content.dart';
import 'app_icon_button.dart';

/// Верх экрана: отступ под строку состояния, «Назад» и заголовок.
/// Обычному экрану хватает `AppPage`, этот нужен, когда содержимое
/// прокручивается по-своему: карта, две колонки.
class AppPageHeader extends StatelessWidget {
  const AppPageHeader(
    this.title, {
    super.key,
    this.maxWidth = AppWidth.page,
    this.bottom = AppSpacing.lg,
  });

  final String title;

  /// Та же ширина, что у содержимого под ним.
  final double maxWidth;

  /// Отступ до содержимого.
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
      bottom: bottom,
    ),
    child: AppContent(maxWidth: maxWidth, child: AppTitleRow(title)),
  );
}

/// «Назад» и заголовок экрана. Возвращаться некуда: один заголовок.
class AppTitleRow extends StatelessWidget {
  const AppTitleRow(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpacing.lg,
    children: [
      if (Navigator.of(context).canPop()) const AppBackButton(),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: context.text.title),
        ),
      ),
    ],
  );
}
