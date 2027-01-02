import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/appearance.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Выбор темы: в профиле клиента, без входа и в кабинете мастера.
class ThemeChooser extends StatelessWidget {
  const ThemeChooser({super.key});

  static String _key(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'theme.light',
    ThemeMode.dark => 'theme.dark',
    // В браузере и на компьютере слово «телефон» было бы неправдой.
    ThemeMode.system => switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => 'theme.phone',
      _ => 'theme.computer',
    },
  };

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppSection(
      title: t('theme.title'),
      child: ListenableBuilder(
        listenable: appearance,
        builder: (context, _) => AppChoiceChips(
          values: ThemeMode.values,
          labelOf: (mode) => t(_key(mode)),
          isSelected: (mode) => mode == appearance.mode,
          onTap: appearance.choose,
        ),
      ),
    );
  }
}
