import 'package:flutter/material.dart';

import '../data/language.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Выбор языка: в профиле клиента, без входа и в кабинете мастера.
class LanguageChooser extends StatelessWidget {
  const LanguageChooser({super.key});

  @override
  Widget build(BuildContext context) => AppSection(
    title: context.t('language.section'),
    child: ListenableBuilder(
      listenable: language,
      builder: (context, _) => AppChoiceChips(
        values: AppLanguage.values,
        labelOf: (value) => value.title,
        isSelected: (value) => value == language.current,
        onTap: language.choose,
      ),
    ),
  );
}
