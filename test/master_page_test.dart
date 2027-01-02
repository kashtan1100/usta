import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:usta/app.dart';
import 'package:usta/data/share.dart';
import 'package:usta/screens/collection/collection_screen.dart';
import 'package:usta/screens/master/collection_card.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/widgets/work_card.dart';

import 'fake_server.dart';

/// Страница мастера: коллекции открываются, мастером можно поделиться.
void main() {
  late FakeServer server;
  setUp(() async => server = await FakeServer.install());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openMaster(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Алишер'));
  }

  /// Категории работ Алишера.
  void setCategories(List<String> categories) {
    final master = server.masters.firstWhere((it) => it['name'] == 'Алишер');
    final works = (master['works'] as List).cast<Map<String, dynamic>>();
    master['works'] = [
      for (final (index, category) in categories.indexed)
        {...works[index % works.length], 'category': category},
    ];
  }

  testWidgets('коллекция открывает свои работы', (tester) async {
    setCategories(['Ванные', 'Трубы', 'Ванные']);
    await openMaster(tester);
    await tap(tester, find.widgetWithText(CollectionCard, 'Ванные'));
    expect(find.byType(CollectionScreen), findsOneWidget);
    expect(find.byType(WorkCard), findsNWidgets(2));
    expect(find.text('Алишер, 2 работы'), findsOneWidget);
    await tap(tester, find.byType(WorkCard).first);
    expect(find.byType(WorkScreen), findsOneWidget);
  });

  testWidgets('в коллекции одна работа: сразу она', (tester) async {
    setCategories(['Ванные', 'Трубы', 'Ванные']);
    await openMaster(tester);
    await tap(tester, find.widgetWithText(CollectionCard, 'Трубы'));
    expect(find.byType(CollectionScreen), findsNothing);
    expect(find.byType(WorkScreen), findsOneWidget);
  });

  testWidgets('поделиться: окно устройства, а нет его, текст скопирован', (
    tester,
  ) async {
    final original = shareWith;
    addTearDown(() => shareWith = original);
    String? shared;
    shareWith = (params) async {
      shared = params.text;
      return ShareResult.unavailable;
    };
    await openMaster(tester);
    await tap(tester, find.byTooltip('Поделиться'));
    expect(shared, contains('Алишер'));
    expect(shared, contains('Мастер из приложения Usta'));
    expect(find.textContaining('Скопировали'), findsNothing);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    shareWith = (_) async => throw Exception('нет окна');
    await tap(tester, find.byTooltip('Поделиться'));
    expect(copied, shared);
    expect(find.textContaining('Скопировали'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });
}
