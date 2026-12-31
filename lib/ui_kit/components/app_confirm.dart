import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_button.dart';

/// Вопрос перед действием, которое нельзя отменить: выйти, удалить.
/// Возвращает true, только если нажали [confirmLabel].
/// [isDanger]: false, если в самом действии ничего плохого нет.
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  required String text,
  required String confirmLabel,
  required String cancelLabel,
  bool isDanger = true,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: context.colors.surface,
      insetPadding: const EdgeInsets.all(AppSpacing.page),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: context.text.section),
              ),
              Text(text, style: context.text.body),
              const SizedBox(height: AppSpacing.sm),
              AppButton(
                label: confirmLabel,
                kind: isDanger ? AppButtonKind.danger : AppButtonKind.primary,
                onPressed: () => Navigator.of(context).pop(true),
              ),
              AppButton(
                label: cancelLabel,
                kind: AppButtonKind.secondary,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return confirmed ?? false;
}
