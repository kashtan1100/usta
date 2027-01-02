import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/data/api.dart';
import 'package:usta/widgets/saving_state.dart';

class _Form extends StatefulWidget {
  const _Form();

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> with SavingState {
  @override
  Widget build(BuildContext context) => Text('$saving');
}

void main() {
  testWidgets('второе нажатие, пока ждём, ничего не отправит', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _Form()));
    final form = tester.state<_FormState>(find.byType(_Form));
    final answer = Completer<void>();
    var sent = 0;
    Future<void> send() {
      sent++;
      return answer.future;
    }

    final first = form.save(send);
    await tester.pump();
    expect(find.text('true'), findsOneWidget);
    expect(await form.save(send), isFalse);
    expect(sent, 1);
    answer.complete();
    expect(await first, isTrue);
    await tester.pump();
    expect(find.text('false'), findsOneWidget);
  });

  testWidgets('экран закрыли раньше ответа: ничего не показываем', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: _Form()));
    final form = tester.state<_FormState>(find.byType(_Form));
    final answer = Completer<void>();
    final saved = form.save(() => answer.future);
    await tester.pumpWidget(const SizedBox());
    answer.completeError(const ApiException(ApiException.offline));
    expect(await saved, isFalse);
    expect(tester.takeException(), isNull);
  });
}
