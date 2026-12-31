import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/translations.dart';
import 'ui_kit/gallery/gallery_screen.dart';
import 'ui_kit/ui_kit.dart';

/// Витрина UI kit, отдельно от приложения:
///
/// ```
/// flutter run -d chrome -t lib/gallery.dart
/// ```
void main() => runApp(const GalleryApp());

class GalleryApp extends StatefulWidget {
  const GalleryApp({super.key});

  @override
  State<GalleryApp> createState() => _GalleryAppState();
}

class _GalleryAppState extends State<GalleryApp> {
  bool _isDark = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Usta UI kit',
      debugShowCheckedModeBanner: false,
      theme: _isDark ? AppTheme.dark : AppTheme.light,
      themeAnimationStyle: AnimationStyle.noAnimation,
      locale: const Locale('ru'),
      supportedLocales: Translations.supportedLocales,
      localizationsDelegates: const [
        Translations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: GalleryScreen(
        isDark: _isDark,
        onDarkChanged: (dark) => setState(() => _isDark = dark),
      ),
    );
  }
}
