import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_content.dart';

/// Белая панель внизу экрана, обычно с одной главной кнопкой.
/// Ставить в `Scaffold.bottomNavigationBar` или в `AppPage.bottom`.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surface,
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        minimum: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg),
          child: AppContent(maxWidth: AppWidth.form, child: child),
        ),
      ),
    );
  }
}
