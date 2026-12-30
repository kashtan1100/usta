import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_icon.dart';

/// Поле ввода с подписью сверху.
///
/// Ошибка: `errorText`. Комментарий в несколько строк: `maxLines: 3`.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.errorText,
    this.keyboardType,
    this.maxLines = 1,
    this.enabled = true,
    this.onChanged,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? errorText;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: AppText.caption.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            minLines: maxLines,
            maxLines: maxLines,
            onChanged: onChanged,
            style: enabled
                ? AppText.input
                : AppText.input.copyWith(color: AppColors.textSecondary),
            decoration: _decoration(hint: hint, errorText: errorText),
          ),
        ),
      ],
    );
  }
}

/// Поле поиска с лупой.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.hint,
    this.controller,
    this.onChanged,
  });

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppText.input,
      decoration: _decoration(hint: hint).copyWith(
        contentPadding: const EdgeInsets.fromLTRB(0, 15, 16, 15),
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 16, right: 10),
          child: AppIcon(AppIcons.search, size: 22),
        ),
        prefixIconConstraints: const BoxConstraints(),
      ),
    );
  }
}

InputDecoration _decoration({String? hint, String? errorText}) {
  OutlineInputBorder border([Color? color]) => OutlineInputBorder(
    gapPadding: 0,
    borderRadius: BorderRadius.circular(AppRadius.control),
    borderSide: color == null
        ? BorderSide.none
        : BorderSide(color: color, width: 2),
  );

  return InputDecoration(
    hintText: hint,
    hintStyle: AppText.input.copyWith(color: AppColors.textSecondary),
    errorText: errorText,
    errorStyle: AppText.small.copyWith(color: AppColors.danger),
    errorMaxLines: 3,
    filled: true,
    fillColor: AppColors.surface,
    // 15 + строка 22 + 15 = высота 52.
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    enabledBorder: border(),
    disabledBorder: border(),
    focusedBorder: border(AppColors.primary),
    errorBorder: border(AppColors.danger),
    focusedErrorBorder: border(AppColors.danger),
  );
}
