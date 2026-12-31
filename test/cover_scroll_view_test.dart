import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/ui_kit/ui_kit.dart';
import 'package:usta/widgets/cover_scroll_view.dart';

void main() {
  testWidgets('Полоска под часами появляется, когда фото уехало', (
    tester,
  ) async {
    await tester.pumpWidget(
      Theme(
        data: AppTheme.light,
        child: const MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.only(top: 40)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: CoverScrollView(
              coverHeight: 200,
              child: SizedBox(height: 3000),
            ),
          ),
        ),
      ),
    );
    final strip = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == AppColors.light.surface,
    );
    expect(strip, findsNothing);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    expect(strip, findsOneWidget);
    expect(tester.getSize(strip).height, 40);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(strip, findsNothing);
  });
}
