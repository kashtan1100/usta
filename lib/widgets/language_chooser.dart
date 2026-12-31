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
      builder: (context, _) => Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final value in AppLanguage.values)
            AppChip(
              label: value.title,
              selected: value == language.current,
              onTap: () => language.choose(value),
            ),
        ],
      ),
    ),
  );
}
