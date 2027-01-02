import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../screens/login/phone_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Раздел, которому нужен вход: что здесь будет и кнопка «Войти».
class SignInPrompt extends StatelessWidget {
  const SignInPrompt({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
  });

  final AppIcons icon;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) => AppEmpty(
    icon: icon,
    title: title,
    hint: hint,
    action: AppButton(
      label: context.t('login.submit'),
      onPressed: () => requireSignIn(context),
    ),
  );
}
