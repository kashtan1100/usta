import 'package:flutter/material.dart';

import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import 'app_content.dart';
import 'app_section.dart';

/// Панель, которая выезжает снизу: короткая форма или выбор, ради которых
/// незачем открывать экран. Клавиатура её не закрывает.
///
/// Закрыть с ответом: `Navigator.of(context).pop(value)`. null: передумали.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: AppWidth.form),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: AppContent(
        child: AppSection(
          title: title,
          child: Builder(builder: builder),
        ),
      ),
    ),
  ),
);
