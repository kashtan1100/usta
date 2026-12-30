import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';

/// Содержимое экрана: поля по бокам, не шире [maxWidth], по центру.
/// Учитывает вырез камеры, когда телефон лежит на боку.
class AppContent extends StatelessWidget {
  const AppContent({
    super.key,
    required this.child,
    this.maxWidth = AppWidth.page,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      minimum: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}
