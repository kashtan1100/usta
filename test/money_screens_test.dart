import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/bookings.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/json.dart';
import 'package:usta/data/session.dart';
import 'package:usta/models/booking.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/booking/booking_screen.dart';
import 'package:usta/screens/estimate/estimate_screen.dart';
import 'package:usta/screens/income/income_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/order/order_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';
import 'money_states.dart';

/// Деньги за работу на экранах: смета, оплата, приёмка, проблема и доход.
void main() {
  const form = MasterForm(
    trades: {Trade.plumber},
    experience: Experience.from1to3,
    fullName: 'Шерзод Каримов',
    districts: 'Чиланзар',
    priceFrom: 150000,
  );

  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
  });

  /// Числа в приложении с неразрывными пробелами.
  Finder text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        (widget.data ?? '')
            .replaceAll(RegExp('[\u00A0\u202F]'), ' ')
            .contains(value),
    description: 'текст «$value»',
  );

  Finder button(String label) =>
      find.ancestor(of: text(label), matching: find.byType(AppButton));

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) =>
          widget is AppTextField && widget.label == label ||
          widget is AppAmountField && widget.label == label,
      description: 'поле «$label»',
    ),
    matching: find.byType(TextField),
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  /// Сообщение внизу уходит, записи обновляются.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  NavigatorState navigator(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> push(WidgetTester tester, Widget screen) async {
    navigator(tester).push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    await server.signIn(form: form);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  /// Открывает запись с этим состоянием.
  Future<Map<String, dynamic>> open(
    WidgetTester tester, {
    bool toMe = false,
    String status = 'working',
    List<String> actions = const [],
    Map<String, dynamic> body = const {},
  }) async {
    await start(tester);
    final json = server.addBooking(
      toMe: toMe,
      status: status,
      actions: actions,
      body: body,
    );
    await bookings.load();
    await push(tester, BookingScreen(bookings.byId(json['id'] as int)!));
    return json;
  }

  int sent(String path) =>
      server.requests.where((request) => request.endsWith(path)).length;

  const answer = [
    'finish',
    'estimate-accept',
    'estimate-change',
    'estimate-decline',
  ];
  Map<String, dynamic> estimate({bool toMe = false, String? payment}) => {
    'estimate': FakeServer.estimateJson([
      FakeServer.estimateItem(toMe: toMe, payment: payment),
    ], toMe: toMe),
  };

  group('смета', () {
    testWidgets('мастер видит расчёт сервера и отправляет', (tester) async {
      await open(tester, toMe: true, actions: ['estimate', 'finish']);
      await tap(tester, button('Составить смету'));
      // Цена за час уже из анкеты.
      expect(find.text('80\u00A0000'), findsOneWidget);
      await tester.enterText(field('Пункт 1'), 'Заменить смеситель');
      await tester.enterText(field('Материалы, сум'), '150000');
      await tester.pumpAndSettle();
      // 1 час по 80 000 и материалы без комиссии.
      expect(text('230 000'), findsOneWidget);
      expect(text('−800'), findsOneWidget);
      expect(text('229 200'), findsOneWidget);
      await tap(tester, button('Отправить клиенту'));
      expect(find.byType(EstimateScreen), findsNothing);
      expect(server.bodies.last['works'], ['Заменить смеситель']);
      expect(server.bodies.last['materials'], 150000);
      expect(text('Отправлено, ждём ответа клиента'), findsOneWidget);
      expect(button('Изменить смету'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('без пункта не отправить, пункт можно убрать', (tester) async {
      await open(tester, toMe: true, actions: ['estimate', 'finish']);
      await tap(tester, button('Составить смету'));
      await tap(tester, button('Отправить клиенту'));
      expect(text('Напишите хотя бы один пункт'), findsOneWidget);
      expect(sent('/estimate'), 0);
      await tap(tester, find.text('Добавить пункт'));
      await tester.enterText(field('Пункт 2'), 'Плитка');
      await tap(tester, find.byTooltip('Убрать пункт 1'));
      expect(field('Пункт 2'), findsNothing);
      expect(find.text('Плитка'), findsOneWidget);
      await tap(tester, button('Отправить клиенту'));
      expect(server.bodies.last['works'], ['Плитка']);
      await wait(tester);
    });

    testWidgets('время занято: берёт ближайшее свободное', (tester) async {
      server.estimateSuggested = [
        {
          'day': '2027-01-06',
          'hours': [9, 12],
        },
      ];
      await open(tester, toMe: true, actions: ['estimate', 'finish']);
      await tap(tester, button('Составить смету'));
      await tester.enterText(field('Пункт 1'), 'Плитка');
      await tap(tester, button('Отправить клиенту'));
      expect(sent('/estimate'), 0);
      await tap(tester, button('Взять ближайшее свободное'));
      await tap(tester, button('Отправить клиенту'));
      expect(server.bodies.last['times'], [
        {
          'day': '2027-01-06',
          'hours': [9, 12],
        },
      ]);
      await wait(tester);
    });

    testWidgets('мастер выбирает окна сам', (tester) async {
      await open(tester, toMe: true, actions: ['estimate', 'finish']);
      await tap(tester, button('Составить смету'));
      await tester.enterText(field('Пункт 1'), 'Плитка');
      await tap(tester, find.text('Выбрать время самому'));
      await tap(tester, find.text('Отдельные окна'));
      await tap(tester, find.text('${FakeServer.day(1).day}'));
      await tap(tester, find.text('9–12'));
      expect(text('Выбрано окон: 1'), findsOneWidget);
      await tap(tester, button('Готово'));
      await tap(tester, button('Отправить клиенту'));
      expect((server.bodies.last['times'] as List).single['hours'], [9]);
      await wait(tester);
    });

    testWidgets('дни подряд: два нажатия, окна на все дни сразу', (
      tester,
    ) async {
      // Все дни в одном месяце, сколько бы ни было сегодня.
      var first = 1;
      while (FakeServer.day(first).month != FakeServer.day(first + 2).month) {
        first++;
      }
      await open(tester, toMe: true, actions: ['estimate', 'finish']);
      await tap(tester, button('Составить смету'));
      await tester.enterText(field('Пункт 1'), 'Плитка');
      await tap(tester, find.text('Выбрать время самому'));
      final day = find.byKey(ValueKey(FakeServer.day(first)));
      if (day.evaluate().isEmpty) {
        await tap(tester, find.byTooltip('Следующий месяц'));
      }
      await tap(tester, day);
      await tap(tester, find.byKey(ValueKey(FakeServer.day(first + 2))));
      await tap(tester, find.text('18–21'));
      await tap(tester, find.textContaining('Поставить в смете'));
      expect(find.textContaining('Поставить в смете'), findsNothing);
      await tap(tester, button('Готово'));
      await tap(tester, button('Отправить клиенту'));
      final body = server.bodies.last;
      final times = (body['times'] as List).cast<Map<String, dynamic>>();
      final hours = [for (final time in times) ...time['hours'] as List];
      expect(
        times.first['day'],
        FakeServer.day(first).toIso8601String().substring(0, 10),
      );
      expect(times.length, 3);
      expect(hours, [9, 12, 15, 9, 12, 15, 9, 12, 15]);
      // Время в смете ровно на отмеченные окна.
      expect(body['minutes'], 9 * 3 * 60);
      await wait(tester);
    });

    testWidgets('клиент соглашается: сумма до списания, один запрос', (
      tester,
    ) async {
      await open(tester, actions: answer, body: estimate());
      await tap(tester, button('Согласиться и оплатить 550 000'));
      expect(find.byType(Dialog), findsOneWidget);
      expect(sent('/estimate-accept'), 0);
      final pay = find
          .descendant(of: find.byType(Dialog), matching: find.byType(AppButton))
          .first;
      await tester.tap(pay);
      await tester.tap(pay, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(sent('/estimate-accept'), 1);
      expect(text('Деньги хранятся у нас'), findsWidgets);
      // Одна карточка с деньгами, тестовая оплата помечена.
      expect(find.text('Оплата'), findsOneWidget);
      expect(find.text('Проезд'), findsNothing);
      expect(button('Есть проблема'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('не прошло: сказано, можно повторить', (tester) async {
      server.failPayment = true;
      await open(tester, actions: answer, body: estimate());
      Future<void> agree() async {
        await tap(tester, button('Согласиться и оплатить'));
        await tap(
          tester,
          find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(AppButton),
              )
              .first,
        );
      }

      await agree();
      expect(text('Оплата не прошла'), findsWidgets);
      expect(text('Деньги хранятся у нас'), findsNothing);
      await wait(tester);
      server.failPayment = false;
      await agree();
      expect(text('Деньги хранятся у нас'), findsWidgets);
      await wait(tester);
    });

    testWidgets('клиент просит изменить', (tester) async {
      await open(tester, actions: answer, body: estimate());
      await tap(tester, button('Попросить изменить'));
      await tap(tester, button('Отправить мастеру'));
      expect(text('Напишите, что изменить'), findsOneWidget);
      await tester.enterText(field('Что изменить'), 'Без труб');
      await tap(tester, button('Отправить мастеру'));
      expect(server.bodies.last, {'estimateId': 1, 'comment': 'Без труб'});
      expect(find.text('Без труб'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('отказ закрывает запись и предупреждает о проезде', (
      tester,
    ) async {
      final json = await open(
        tester,
        actions: answer,
        body: {
          ...estimate(),
          'travel': FakeServer.travelJson(
            offers: [50000],
            agreed: true,
            payment: 'released',
          ),
        },
      );
      await tap(tester, button('Отказаться'));
      expect(text('Плата за проезд остаётся мастеру'), findsOneWidget);
      await tap(tester, button('Отказаться'));
      expect(json['status'], 'closed');
      await wait(tester);
    });

    testWidgets('смету заменили, пока клиент читал: ничего не списали', (
      tester,
    ) async {
      final json = await open(tester, actions: answer, body: estimate());
      await tap(tester, button('Согласиться и оплатить'));
      json.addAll({
        'estimate': FakeServer.estimateJson([
          FakeServer.estimateItem(status: 'replaced'),
          FakeServer.estimateItem(id: 2, version: 2, labor: 900000),
        ]),
      });
      await bookings.load();
      await tester.pumpAndSettle();
      await tap(
        tester,
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(AppButton),
            )
            .first,
      );
      expect(server.bodies.last['total'], 550000);
      expect(json['bill']['payment'], isNull);
      expect(text('Мастер прислал новую смету'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('мастер дополняет согласованную смету', (tester) async {
      await open(
        tester,
        toMe: true,
        actions: ['finish', 'extra'],
        body: {
          'estimate': FakeServer.estimateJson([
            FakeServer.estimateItem(
              status: 'approved',
              payment: 'paid',
              toMe: true,
            ),
          ], toMe: true),
          'bill': FakeServer.billJson(
            payment: 'paid',
            amount: 550000,
            toMe: true,
          ),
        },
      );
      await tap(tester, button('Дополнить смету'));
      await tester.enterText(field('Пункт 1'), 'Ещё одна труба');
      await tester.enterText(field('Материалы, сум'), '40000');
      await tester.pumpAndSettle();
      await tap(tester, button('Отправить клиенту'));
      expect(server.requests.where((r) => r.endsWith('/extra')), isNotEmpty);
      expect(server.bodies.last['minutes'], 0);
      expect(find.text('Дополнение к смете'), findsOneWidget);
      await wait(tester);
    });
  });

  group('после работы', () {
    Map<String, dynamic> held({String payment = 'paid'}) => {
      'bill': FakeServer.billJson(payment: payment, amount: 550000),
      'acceptance': {
        'state': 'waiting',
        'acceptBy': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 24))
            .toIso8601String(),
        'at': null,
        'by': null,
      },
    };

    testWidgets('клиент принимает работу, потом отзыв', (tester) async {
      await open(
        tester,
        status: 'done',
        actions: ['accept-work', 'work-problem'],
        body: held(),
      );
      expect(text('Оценить мастера можно, когда примете'), findsOneWidget);
      expect(button('Оставить отзыв'), findsNothing);
      await tap(tester, button('Принять работу'));
      expect(text('550 000 сум уйдут мастеру'), findsOneWidget);
      await tap(tester, button('Принять работу'));
      expect(sent('/accept-work'), 1);
      expect(button('Оставить отзыв'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('есть проблема: деньги остановлены', (tester) async {
      await open(
        tester,
        status: 'done',
        actions: ['accept-work', 'work-problem'],
        body: held(),
      );
      await tap(tester, button('Есть проблема'));
      await tester.enterText(field('Что не так'), 'Кран течёт');
      await tap(tester, button('Отправить'));
      expect(server.bodies.last, {'reason': 'Кран течёт'});
      expect(text('Деньги остановлены'), findsOneWidget);
      expect(text('Кран течёт'), findsOneWidget);
      await wait(tester);
    });

    testWidgets('цены нет: клиент платит свою сумму', (tester) async {
      server.failPayment = true;
      await open(tester, status: 'done', actions: ['work-pay', 'work-own']);
      expect(text('Мастер не назвал цену'), findsOneWidget);
      expect(text('Оценить мастера можно после оплаты'), findsOneWidget);
      await tap(tester, button('Оплатить работу'));
      await tester.enterText(field('Сумма за работу, сум'), '300013');
      await tester.pumpAndSettle();
      Finder first() => find
          .descendant(of: find.byType(Dialog), matching: find.byType(AppButton))
          .first;
      await tap(tester, button('Оплатить 300 013'));
      await tap(tester, first());
      // Панель осталась, введённое тоже.
      expect(text('Оплата не прошла'), findsWidgets);
      expect(find.byType(BottomSheet), findsOneWidget);
      server.failPayment = false;
      expect(sent('/work-own'), 1);
      await tester.pumpAndSettle();
    });

    testWidgets('мастер называет цену с материалами', (tester) async {
      await open(tester, toMe: true, status: 'done', actions: ['work-offer']);
      await tap(tester, button('Назвать цену'));
      await tester.enterText(field('Сумма за работу, сум'), '200000');
      await tester.enterText(field('Из них материалы, сум'), '300000');
      await tap(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(AppButton),
        ),
      );
      expect(text('Материалы не могут стоить больше'), findsOneWidget);
      await tester.enterText(field('Из них материалы, сум'), '50000');
      await tap(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(AppButton),
        ),
      );
      expect(server.bodies.last, {'price': 200000, 'materials': 50000});
      await wait(tester);
    });

    testWidgets('мастер соглашается на сумму клиента', (tester) async {
      await open(
        tester,
        toMe: true,
        status: 'done',
        actions: ['work-accept', 'work-offer'],
        body: {
          'bill': FakeServer.billJson(
            offers: [('master', 300000), ('client', 250000)],
            toMe: true,
          ),
        },
      );
      expect(text('Клиент предлагает 250 000'), findsOneWidget);
      await tap(tester, button('Принять 250 000'));
      await tap(
        tester,
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(AppButton),
            )
            .first,
      );
      expect(server.bodies.last['price'], 250000);
      expect(text('247 500'), findsOneWidget);
      await wait(tester);
    });
  });

  group('код', () {
    for (final isPaid in [true, false]) {
      testWidgets('предупреждение, проезд оплачен: $isPaid', (tester) async {
        await open(
          tester,
          status: 'accepted',
          actions: ['cancel'],
          body: {
            'travel': isPaid
                ? FakeServer.travelJson(
                    offers: [50000],
                    agreed: true,
                    payment: 'paid',
                  )
                : null,
          },
        );
        final notice = tester.widget<AppNotice>(find.byType(AppNotice));
        expect(notice.title, contains('Не сообщайте'));
        expect(notice.text!.contains('50'), isPaid);
        expect(notice.text!.contains('вернуть деньги не сможем'), isPaid);
        if (isPaid) expect(text('хранятся у нас'), findsWidgets);
      });
    }

    testWidgets('мастеру сказано не спрашивать заранее', (tester) async {
      await open(tester, toMe: true, status: 'accepted', actions: ['arrive']);
      expect(text('Заранее не просите'), findsOneWidget);
    });
  });

  testWidgets('неоплаченный счёт ведёт к оплате, форма остаётся', (
    tester,
  ) async {
    await start(tester);
    await session.setName('Нигора');
    final json = server.addBooking(
      status: 'done',
      actions: ['work-pay', 'work-offer'],
      body: {
        'bill': FakeServer.billJson(
          offers: [('master', 300000)],
          overdue: true,
        ),
      },
    );
    server.blockBooking = (
      error: 'unpaidWork',
      details: {'bookingId': json['id'] as int},
    );
    await push(tester, OrderScreen(master: catalog.masters![3]));
    await tester.enterText(find.byType(TextField).first, 'Повесить люстру');
    await tap(tester, find.text('${FakeServer.day(1).day}'));
    await tap(tester, find.text('9–12'));
    if (field('Адрес').evaluate().isNotEmpty) {
      await tester.enterText(field('Адрес'), 'Чиланзар, 5');
    } else {
      await tester.enterText(find.byType(TextField).last, 'Чиланзар, 5');
    }
    await tap(tester, button('Отправить'));
    expect(text('Сначала оплатите прошлую работу'), findsOneWidget);
    await tap(tester, button('Перейти к оплате'));
    expect(find.byType(BookingScreen), findsOneWidget);
    expect(button('Оплатить 300 000'), findsOneWidget);
    navigator(tester).pop();
    await tester.pumpAndSettle();
    expect(find.text('Повесить люстру'), findsOneWidget);
  });

  testWidgets('экран растянули, пока открыт вопрос: ответ уходит', (
    tester,
  ) async {
    await start(tester);
    final json = server.addBooking(toMe: true);
    await bookings.load();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Записи'));
    await tap(tester, button('Принять'));
    expect(find.byType(BottomSheet), findsOneWidget);
    tester.view.physicalSize = const Size(1440, 1200);
    await tester.pumpAndSettle();
    await tap(
      tester,
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(AppButton),
          )
          .last,
    );
    expect(json['status'], 'accepted');
    await wait(tester);
  });

  testWidgets('доход: итог, комиссия и честно о выводе', (tester) async {
    await start(tester);
    server.earnings = incomeJson();
    await push(tester, const IncomeScreen());
    expect(text('13 475 500'), findsOneWidget);
    expect(text('Комиссия сервиса, 1%'), findsNWidgets(2));
    expect(text('Вывести деньги на карту пока нельзя'), findsOneWidget);
    expect(text('вернули клиенту'), findsOneWidget);
  });

  testWidgets('цена за час: в кабинете и на странице мастера', (tester) async {
    await start(tester);
    await session.saveMasterForm(form.copyWith(hourPrice: () => 90000));
    expect(session.ownMaster!.hourPrice, 90000);
    await push(tester, MasterScreen(master: session.ownMaster!));
    expect(text('Час работы: 90 000'), findsOneWidget);
  });

  testWidgets('список знает, чья очередь', (tester) async {
    await start(tester);
    Future<Booking> add(bool toMe, List<String> actions, [Object? more]) async {
      final json = server.addBooking(
        toMe: toMe,
        status: 'working',
        actions: actions,
        body: {...?more as Map<String, dynamic>?},
      );
      await bookings.load();
      return bookings.byId(json['id'] as int)!;
    }

    final now = DateTime.now();
    final asked = await add(false, answer, estimate());
    final waits = await add(true, ['finish', 'estimate'], estimate(toMe: true));
    final empty = await add(true, ['finish', 'estimate']);
    expect(asked.needsMe(now), true);
    expect(waits.needsMe(now), false);
    expect(empty.needsMe(now), true);
  });

  testWidgets('о цене старой записи с отзывом не напоминаем', (tester) async {
    await start(tester);
    Booking done(Map<String, dynamic>? review) => bookingFromJson(
      server.addBooking(
        toMe: true,
        status: 'done',
        actions: ['work-offer'],
        body: {'review': review},
      ),
    );

    final now = DateTime.now();
    expect(done(null).needsMe(now), true);
    final old = done({
      'stars': 5,
      'text': '',
      'tags': <String>[],
      'photos': <String>[],
      'author': 'Нигора',
      'at': now.toUtc().toIso8601String(),
    });
    expect(old.needsMe(now), false);
    expect(old.can(BookingAction.workOffer), true);
  });
}
