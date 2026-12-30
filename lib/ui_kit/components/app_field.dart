import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';

/// Часть формы, которая не поле ввода: подпись как у `AppTextField`,
/// под ней чипы, фото или звёзды и текст ошибки.
class AppField extends StatelessWidget {
  const AppField({
    super.key,
    required this.label,
    required this.child,
    this.errorText,
  });

  final String label;
  final Widget child;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final errorText = this.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(
          label,
          style: AppText.caption.copyWith(fontWeight: FontWeight.w500),
        ),
        child,
        if (errorText != null) AppErrorText(errorText),
      ],
    );
  }
}

/// Текст ошибки под частью формы. У полей ввода свой: `errorText`.
class AppErrorText extends StatelessWidget {
  const AppErrorText(this.text, {super.key, this.textAlign});

  final String text;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: textAlign,
    style: AppText.small.copyWith(color: AppColors.danger),
  );
}

/// Прокручивает форму к полю с ошибкой. [field]: ключ этого поля.
/// Звать вместе с setState, который показывает ошибки.
void scrollToField(GlobalKey field) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = field.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      alignment: 0.1,
      duration: const Duration(milliseconds: 250),
    );
  });
}
