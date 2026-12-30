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

class GalleryApp extends StatelessWidget {
  const GalleryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Usta UI kit',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('ru'),
      supportedLocales: Translations.supportedLocales,
      localizationsDelegates: const [
        Translations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: const GalleryScreen(),
    );
  }
}
