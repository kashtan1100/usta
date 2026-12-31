import 'package:flutter/material.dart';

import '../../data/language.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/welcome_page.dart';

/// Самый первый вопрос: на каком языке говорить. Приложение переключается
/// сразу по нажатию, а с выбора роли сюда можно вернуться.
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: language,
    builder: (context, _) => WelcomePage(
      title: context.t('language.title'),
      hint: context.t('language.hint'),
      // Ниже, чем у роли: вариантов четыре.
      coverHeight: 180,
      button: AppButton(
        label: context.t('common.continue'),
        onPressed: language.confirm,
      ),
      options: [
        for (final value in AppLanguage.values)
          AppOptionCard(
            mark: value.mark,
            title: value.title,
            selected: value == language.current,
            onTap: () => language.choose(value),
          ),
      ],
    ),
  );
}
