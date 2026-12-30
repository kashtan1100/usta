import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/session.dart';
import 'l10n/translations.dart';
import 'screens/home/home_screen.dart';
import 'screens/role/role_screen.dart';
import 'ui_kit/ui_kit.dart';

class UstaApp extends StatelessWidget {
  const UstaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Usta',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('ru'),
      supportedLocales: Translations.supportedLocales,
      localizationsDelegates: const [
        Translations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      // Роль не выбрали или вышли из аккаунта: начинаем с вопроса «Кто вы?».
      home: ListenableBuilder(
        listenable: session,
        builder: (_, _) =>
            session.role == null ? const RoleScreen() : const HomeScreen(),
      ),
    );
  }
}
