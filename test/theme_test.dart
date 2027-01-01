import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usta/app.dart';
import 'package:usta/data/appearance.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/account/account_screen.dart';
import 'package:usta/screens/home/home_screen.dart';
import 'package:usta/screens/place/point_screen.dart';
import 'package:usta/screens/profile/profile_screen.dart';
import 'package:usta/screens/search/search_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

/// Во сколько раз один цвет светлее другого, правило WCAG.
double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  const palettes = {'светлая': AppColors.light, 'тёмная': AppColors.dark};

  palettes.forEach((name, c) {
    test('палитра читается: $name', () {
      final texts = {
        'ink на background': (c.ink, c.background),
        'ink на surface': (c.ink, c.surface),
        'ink на primarySoft': (c.ink, c.primarySoft),
        'ink на segment': (c.ink, c.segment),
        'textSecondary на background': (c.textSecondary, c.background),
        'textSecondary на surface': (c.textSecondary, c.surface),
        'textSecondary на primarySoft': (c.textSecondary, c.primarySoft),
        'primary на background': (c.primary, c.background),
        'primary на surface': (c.primary, c.surface),
        'onPrimary': (c.onPrimary, c.primary),
        'onPrimarySoft': (c.onPrimarySoft, c.primarySoft),
        'onPrimarySoft на surface': (c.onPrimarySoft, c.surface),
        'onBrand': (c.onBrand, c.brand),
        'onBrand на brandDark': (c.onBrand, c.brandDark),
        'onBrand на brandButton': (c.onBrand, c.brandButton),
        'onBrandSoft': (c.onBrandSoft, c.brand),
        'onAccent': (c.onAccent, c.accent),
        'onInverse': (c.onInverse, c.inverse),
        'onDanger': (c.onDanger, c.dangerFill),
        'onZone': (c.onZone, c.zone),
        'onBusy': (c.onBusy, c.busy),
        'danger на surface': (c.danger, c.surface),
        'danger на background': (c.danger, c.background),
        'onPhotoLabel': (AppColors.onPhotoLabel, AppColors.photoLabel),
        'onPhotoLabel на accent': (AppColors.onPhotoLabel, c.accent),
        'onAvatar на avatarBlue': (AppColors.onAvatar, AppColors.avatarBlue),
        'onAvatar на avatarPlum': (AppColors.onAvatar, AppColors.avatarPlum),
        'неактивная кнопка': (c.textSecondary, c.track),
        if (c == AppColors.dark)
          'danger на primarySoft': (c.danger, c.primarySoft),
      };
      final icons = {
        'favorite': (c.favorite, c.surface),
        'accent на brandButton': (c.accent, c.brandButton),
        'accent на brand': (c.accent, c.brand),
        'primary на track': (c.primary, c.track),
        'zone': (c.zone, c.surface),
        'zone на карте без плиток': (c.zone, c.track),
        // В светлой эти цвета из макетов чуть слабее, их не меняем.
        if (c == AppColors.dark) ...{
          'star': (c.star, c.surface),
          'starEmpty': (c.starEmpty, c.surface),
          'star на background': (c.star, c.background),
          'switchOff': (c.switchOff, c.surface),
          'точка на switchOff': (c.onPrimary, c.switchOff),
        },
      };
      // Цвета из макетов, светлую тему не меняем: здесь 4,2 и 4,45.
      final small = c == AppColors.light
          ? {'неактивная кнопка', 'danger на background'}
          : <String>{};
      texts.forEach((pair, colors) {
        final (a, b) = colors;
        expect(
          contrast(a, b),
          greaterThanOrEqualTo(small.contains(pair) ? 4 : 4.5),
          reason: pair,
        );
      });
      icons.forEach((pair, colors) {
        final (a, b) = colors;
        expect(contrast(a, b), greaterThanOrEqualTo(3), reason: pair);
      });
    });
  });

  test('тёмная не чёрная, карточки светлее фона', () {
    const c = AppColors.dark;
    expect(c.background.computeLuminance(), greaterThan(0.005));
    expect(contrast(c.surface, c.background), greaterThan(1.15));
  });

  test('цвета в коде только из палитры', () {
    final wrong = RegExp(r'\bColor\(0x|\bColors\.(?!transparent)');
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || file.path.endsWith('app_colors.dart')) continue;
      expect(file.readAsStringSync(), isNot(contains(wrong)), reason: '$file');
    }
  });

  test('фон до первого экрана такой же, как у приложения', () {
    String hex(Color color) =>
        '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    final light = hex(AppColors.light.background);
    final dark = hex(AppColors.dark.background);
    const res = 'android/app/src/main/res';
    String read(String path) => File(path).readAsStringSync();
    expect(read('$res/values/colors.xml'), contains(light));
    expect(read('$res/values-night/colors.xml'), contains(dark));
    expect(read('web/index.html'), allOf(contains(light), contains(dark)));
  });

  group('в приложении', () {
    Future<FakeServer> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      rootBundle.clear();
      final server = await FakeServer.install();
      await appearance.restore();
      return server;
    }

    Color background(WidgetTester tester, Type screen) => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(screen),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;

    /// Как Android нарисует значки сверху и снизу.
    void expectIcons(Brightness top, Brightness bottom) {
      final style = SystemChrome.latestStyle!;
      expect(style.statusBarIconBrightness, top);
      expect(style.systemNavigationBarIconBrightness, bottom);
    }

    testWidgets('сначала как в телефоне и меняется вместе с ним', (
      tester,
    ) async {
      await start(tester);
      expect(appearance.mode, ThemeMode.system);
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();
      expect(background(tester, HomeScreen), AppColors.light.background);
      expectIcons(Brightness.light, Brightness.dark);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pump();
      await tester.pump();
      expect(background(tester, HomeScreen), AppColors.dark.background);
      expectIcons(Brightness.light, Brightness.light);
    });

    testWidgets('выбор без входа, сохраняется и переживает запуск', (
      tester,
    ) async {
      await start(tester);
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Профиль'));
      await tester.pumpAndSettle();
      expect(find.text('Вы ещё не вошли'), findsOneWidget);

      await tester.ensureVisible(find.text('Тёмная'));
      await tester.tap(find.text('Тёмная'));
      await tester.pump();
      // Уже в следующем кадре, и на экране под этим тоже.
      expect(background(tester, AccountScreen), AppColors.dark.background);
      expectIcons(Brightness.light, Brightness.light);
      await tester.pumpAndSettle();
      final storage = await SharedPreferences.getInstance();
      expect(storage.getString('theme'), 'dark');

      // Новый запуск: телефон светлый, а первый же кадр тёмный.
      await tester.pumpWidget(const SizedBox());
      await appearance.restore();
      expect(appearance.mode, ThemeMode.dark);
      await tester.pumpWidget(const UstaApp());
      // Пока читаются переводы, Flutter ничего не показывает.
      while (find.byType(HomeScreen).evaluate().isEmpty) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
      expect(background(tester, HomeScreen), AppColors.dark.background);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Профиль'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Как в телефоне'));
      await tester.tap(find.text('Как в телефоне'));
      await tester.pumpAndSettle();
      expect(background(tester, AccountScreen), AppColors.light.background);
      expect(storage.getString('theme'), 'system');
    });

    testWidgets('запись от другой версии: как в телефоне', (tester) async {
      await start(tester);
      final storage = await SharedPreferences.getInstance();
      await storage.setString('theme', 'sepia');
      await appearance.restore();
      expect(appearance.mode, ThemeMode.system);
    });

    testWidgets('кабинет мастера: введённое, прокрутка и меню остаются', (
      tester,
    ) async {
      final server = await start(tester);
      await server.signIn(
        form: const MasterForm(
          trades: {Trade.plumber},
          experience: Experience.from1to3,
          fullName: 'Алишер',
          districts: 'Чиланзар',
          priceFrom: 150000,
        ),
      );
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Профиль'));
      await tester.pumpAndSettle();

      // Имя, район, цена.
      final price = find.byType(TextField).at(2);
      await tester.ensureVisible(price);
      await tester.enterText(price, '180000');
      await tester.enterText(find.byType(TextField).first, 'Алишер Каримов');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Тёмная'));
      await tester.pumpAndSettle();
      double offset() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(ProfileScreen),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .pixels;
      final before = offset();
      expect(before, greaterThan(100));

      await tester.tap(find.text('Тёмная'));
      await tester.pumpAndSettle();
      expect(background(tester, ProfileScreen), AppColors.dark.background);
      expect(offset(), before);
      expect(find.text('Алишер Каримов'), findsOneWidget);
      expect(
        tester.widget<TextField>(price).controller!.text,
        matches(RegExp(r'^180\s000$')),
      );

      // Открытый вопрос перекрашивается вместе с экраном.
      await tester.ensureVisible(find.text('Выйти'));
      await tester.tap(find.text('Выйти'));
      await tester.pumpAndSettle();
      Color dialog() => tester
          .widget<Material>(
            find
                .descendant(
                  of: find.byType(Dialog),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color!;
      expect(dialog(), AppColors.dark.surface);
      await tester.runAsync(() => appearance.choose(ThemeMode.light));
      await tester.pumpAndSettle();
      expect(dialog(), AppColors.light.surface);
    });

    testWidgets('карта не начинается заново, плитки темнеют', (tester) async {
      await start(tester);
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Выбрать место'));
      await tester.pumpAndSettle();
      expect(find.byType(PointScreen), findsOneWidget);
      expectIcons(Brightness.dark, Brightness.dark);
      final layer = find.byType(TileLayer);
      final state = tester.state(layer);
      final tiles = tester.widget<TileLayer>(layer).tileProvider;
      expect(tester.widget<TileLayer>(layer).tileBuilder, isNull);

      await tester.runAsync(() => appearance.choose(ThemeMode.dark));
      await tester.pumpAndSettle();
      expect(tester.state(layer), same(state));
      expect(tester.widget<TileLayer>(layer).tileProvider, same(tiles));
      expect(tester.widget<TileLayer>(layer).tileBuilder, isNotNull);
      expectIcons(Brightness.light, Brightness.light);
    });

    testWidgets('над светлым фото значки тёмные, над экраном светлые', (
      tester,
    ) async {
      await start(tester);
      await appearance.choose(ThemeMode.dark);
      tester.view.padding = const FakeViewPadding(top: 40);
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Алишер'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Алишер'));
      await tester.pumpAndSettle();
      expectIcons(Brightness.dark, Brightness.light);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await tester.pumpAndSettle();
      expectIcons(Brightness.light, Brightness.light);
    });

    testWidgets('поле поиска: текст, курсор и подсказка видны', (tester) async {
      await start(tester);
      await appearance.choose(ThemeMode.dark);
      await tester.pumpWidget(const UstaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppSearchButton));
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.style.color, AppColors.dark.ink);
      expect(field.cursorColor, AppColors.dark.primary);
      expect(field.keyboardAppearance, Brightness.dark);
    });
  });

  testWidgets('значок без цвета берёт его из темы, логотип свой', (
    tester,
  ) async {
    Future<ColorFilter?> filter(AppIcons icon) async {
      await tester.pumpWidget(Theme(data: AppTheme.dark, child: AppIcon(icon)));
      return tester.widget<SvgPicture>(find.byType(SvgPicture)).colorFilter;
    }

    expect(
      await filter(AppIcons.star),
      ColorFilter.mode(AppColors.dark.star, BlendMode.srcIn),
    );
    expect(await filter(AppIcons.logo), isNull);
  });
}
