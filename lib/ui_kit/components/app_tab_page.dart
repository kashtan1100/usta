import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_content.dart';

/// Раздел главного меню: крупный заголовок без «Назад» и прокрутка. Меню
/// рисует главная, поэтому своего `Scaffold` здесь нет.
class AppTabPage extends StatelessWidget {
  const AppTabPage({
    super.key,
    required this.title,
    required this.children,
    this.maxWidth = AppWidth.page,
  });

  final String title;
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.only(
      top: MediaQuery.paddingOf(context).top + AppSpacing.page,
      bottom: 24,
    ),
    child: AppContent(
      maxWidth: maxWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xl,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: context.text.display),
          ),
          ...children,
        ],
      ),
    ),
  );
}
