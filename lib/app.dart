import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/appearance.dart';
import 'data/language.dart';
import 'data/session.dart';
import 'l10n/translations.dart';
import 'screens/blocked/blocked_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/language/language_screen.dart';
import 'screens/role/role_screen.dart';
import 'ui_kit/ui_kit.dart';
import 'widgets/call_host.dart';

/// Всё приложение: тема, язык, звонки поверх экранов и первый экран.
class UstaApp extends StatelessWidget {
  const UstaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return CallListener(
      child: ListenableBuilder(
        listenable: Listenable.merge([appearance, language]),
        builder: (context, _) => MaterialApp(
          navigatorKey: appNavigator,
          builder: (_, child) => CallHost(child: child!),
          title: 'Usta',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: appearance.mode,
          // Сразу: переход шёл бы через серое, где текста не видно.
          themeAnimationStyle: AnimationStyle.noAnimation,
          locale: language.current.locale,
          supportedLocales: Translations.supportedLocales,
          localizationsDelegates: const [
            Translations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          // Роль не выбрали или вышли из аккаунта: начинаем с вопроса «Кто вы?»,
          // а в самый первый раз с языка.
          home: ListenableBuilder(
            listenable: Listenable.merge([session, language]),
            builder: (_, _) => session.block != null
                ? const BlockedScreen()
                : session.role != null
                ? const HomeScreen()
                : language.asking
                ? const LanguageScreen()
                : const RoleScreen(),
          ),
        ),
      ),
    );
  }
}
