import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usta/app.dart';
import 'package:usta/data/calls.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/chats.dart';
import 'package:usta/data/reviews.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/models/chat.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/order.dart';
import 'package:usta/models/review.dart';
import 'package:usta/models/trade.dart';
import 'package:usta/screens/chat/chat_screen.dart';
import 'package:usta/screens/master/master_screen.dart';
import 'package:usta/screens/master/review_card.dart';
import 'package:usta/screens/order/order_screen.dart';
import 'package:usta/screens/review/review_screen.dart';
import 'package:usta/screens/work/work_screen.dart';
import 'package:usta/ui_kit/ui_kit.dart';

import 'fake_server.dart';

void main() {
  final alisher = testMasters[0];
  final jasur = testMasters[3];

  late FakeServer server;

  setUp(() async {
    server = await FakeServer.install();
    calls.end();
    chats.reset();
    reviews.reset();
  });

  Order order({int master = 3}) => Order(
    master: testMasters[master],
    task: 'Течёт кран',
    day: OrderDay.tomorrow,
    time: OrderTime.morning,
    address: 'Чиланзар, дом 12',
    created: DateTime.now(),
  );

  Review review(int stars) => Review(author: null, stars: stars, text: '');

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    rootBundle.clear();
    await tester.pumpWidget(const UstaApp());
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(AppTextField, label),
        matching: find.byType(TextField),
      ),
      text,
    );
    await tester.pumpAndSettle();
  }

  bool selected(WidgetTester tester, String chip) =>
      tester.widget<AppChip>(find.widgetWithText(AppChip, chip)).selected;

  test('рейтинг: среднее прежних и новых оценок', () async {
    await catalog.load();
    // 22 отзыва со средним 4,3.
    expect((jasur.rating, jasur.reviewsCount), (4.3, 22));
    reviews.send(order(), review(1));
    var current = currentMaster(jasur);
    expect(current.reviewsCount, 23);
    expect(current.rating, closeTo((4.3 * 22 + 1) / 23, 1e-9));

    reviews.send(order(), review(5));
    // Повторный пересчёт прежние отзывы второй раз не прибавляет.
    current = currentMaster(currentMaster(jasur));
    expect(current.reviewsCount, 24);
    expect(current.rating, closeTo((4.3 * 22 + 1 + 5) / 24, 1e-9));
    expect(current.reviews.map((review) => review.stars), [5, 1, 4]);

    // Остальных мастеров это не касается.
    expect(currentMaster(alisher).reviewsCount, alisher.reviewsCount);
  });

  test('рейтинг: первый отзыв нового мастера', () async {
    await server.signIn(
      form: const MasterForm(
        trades: {Trade.plumber},
        experience: Experience.from1to3,
        fullName: 'Шерзод Каримов',
        districts: 'Чиланзар',
        priceFrom: 150000,
      ),
    );
    final master = session.ownMaster!;
    expect(master.withReviews(const []).rating, isNull);
    final rated = master.withReviews([review(4)]);
    expect((rated.rating, rated.reviewsCount), (4.0, 1));
  });

  test('на одну заявку один отзыв', () async {
    await catalog.load();
    final one = order();
    reviews
      ..send(one, review(5))
      ..send(one, review(1));
    expect(reviews.forOrder(one)!.stars, 5);
    expect(currentMaster(jasur).reviewsCount, 23);
  });

  test('на прошедшее время сегодня не записаться', () {
    final noon = DateTime(2026, 3, 4, 12);
    bool free(OrderTime time, OrderDay? day) => time.isFree(day, noon);
    expect(free(OrderTime.morning, OrderDay.today), isFalse);
    expect(free(OrderTime.noon, OrderDay.today), isTrue);
    expect(free(OrderTime.morning, OrderDay.tomorrow), isTrue);
    expect(free(OrderTime.morning, null), isTrue);
    expect(OrderDay.tomorrow.date(DateTime(2026, 12, 31, 22)), DateTime(2027));
  });

  testWidgets('заявка: проверка полей', (tester) async {
    await start(tester);
    await tap(tester, find.text('Жасур'));
    await tap(tester, find.text('Позвать мастера'));
    expect(find.byType(OrderScreen), findsOneWidget);
    expect(find.text('Хочу так же'), findsNothing);

    const errors = [
      'Напишите, что нужно сделать',
      'Выберите, когда нужен мастер',
      'Выберите удобное время',
      'Напишите адрес',
    ];
    for (final error in errors) {
      expect(find.text(error), findsNothing);
    }
    await type(tester, 'Что нужно сделать', '   ');
    await tap(tester, find.text('Отправить заявку'));
    for (final error in errors) {
      expect(find.text(error), findsOneWidget);
    }
    expect(chats.withMaster(jasur).messages, isEmpty);

    await type(tester, 'Что нужно сделать', 'Течёт кран');
    await type(tester, 'Адрес', 'Чиланзар, дом 12');
    // Не срочно: время не обязательно.
    await tap(tester, find.text('Не срочно'));
    for (final error in errors) {
      expect(find.text(error), findsNothing);
    }
    await tap(tester, find.text('На неделе'));
    expect(find.text('Выберите удобное время'), findsOneWidget);
    await tap(tester, find.text('12–15'));
    await tap(tester, find.text('15–18'));
    expect(selected(tester, '12–15'), isFalse);
    expect(selected(tester, '15–18'), isTrue);

    await tap(tester, find.text('Отправить заявку'));
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('На неделе, 15–18'), findsOneWidget);
  });

  testWidgets('заявка из работы попадает в чат', (tester) async {
    await start(tester);
    chats.setDraft(chats.withMaster(alisher), 'Не отправлено');
    await tap(tester, find.text('Алишер'));
    await tap(tester, find.text('Мойка и смеситель'));
    await tap(tester, find.text('Хочу так же'));
    expect(find.byType(OrderScreen), findsOneWidget);
    expect(find.text('Мойка и смеситель'), findsOneWidget);

    await type(tester, 'Что нужно сделать', ' Такую же мойку ');
    await type(tester, 'Адрес', 'Чиланзар, дом 12');
    await tap(tester, find.text('Завтра'));
    await tap(tester, find.text('9–12'));
    for (final photo in ['Фото 1', 'Фото 5']) {
      await tap(tester, find.byType(AppPhotoButton));
      await tap(tester, find.bySemanticsLabel(photo));
    }
    await tap(tester, find.byTooltip('Убрать фото').first);
    await tap(tester, find.text('Отправить заявку'));

    expect(find.byType(ChatScreen), findsOneWidget);
    final chat = chats.withMaster(alisher);
    final sent = (chat.messages.last as OrderMessage).order;
    expect(sent.work!.title, alisher.works[1].title);
    expect(sent.task, 'Такую же мойку');
    expect(sent.photos, ['faucet']);
    expect((sent.day, sent.time), (OrderDay.tomorrow, OrderTime.morning));
    expect(chat.draft, 'Не отправлено');

    expect(find.text('Заявка мастеру'), findsOneWidget);
    expect(find.text('Такую же мойку'), findsOneWidget);
    expect(find.text('Чиланзар, дом 12'), findsOneWidget);
    // Точная дата, а не «Завтра».
    expect(find.text('Завтра'), findsNothing);
    expect(find.textContaining(', 9–12'), findsOneWidget);

    // «Назад» ведёт к работе, а не к отправленной форме.
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(OrderScreen), findsNothing);
    expect(find.byType(WorkScreen), findsOneWidget);
  });

  testWidgets('отзыв: из чата на страницу мастера и в каталог', (tester) async {
    chats.sendOrder(order());
    await start(tester);
    await tap(tester, find.text('Чаты'));
    expect(find.text('Заявка мастеру'), findsOneWidget);
    await tap(tester, find.text('Жасур'));
    await tap(tester, find.text('Оставить отзыв'));
    expect(find.byType(ReviewScreen), findsOneWidget);

    await tap(tester, find.text('Отправить отзыв'));
    expect(find.text('Поставьте оценку'), findsOneWidget);
    expect(currentMaster(jasur).reviewsCount, 22);

    await tap(tester, find.bySemanticsLabel('1/5'));
    expect(find.text('Поставьте оценку'), findsNothing);
    // Порядок нажатий не важен, повторное нажатие снимает.
    for (final tag in ['Вежливый', 'В срок', 'Чисто', 'Чисто']) {
      await tap(tester, find.text(tag));
    }
    await type(tester, 'Комментарий', ' Кран снова течёт. ');
    await tap(tester, find.byType(AppPhotoButton));
    await tap(tester, find.bySemanticsLabel('Фото 5'));
    await tap(tester, find.text('Отправить отзыв'));

    expect(find.byType(MasterScreen), findsOneWidget);
    expect(find.text('Отзыв отправлен'), findsOneWidget);
    expect(find.text('4,2'), findsOneWidget);
    expect(find.text('23 отзыва'), findsOneWidget);
    expect(find.text('Все 23'), findsOneWidget);
    final card = find.byType(ReviewCard).first;
    for (final text in ['Вы', 'В срок, Вежливый', 'Кран снова течёт.']) {
      expect(
        find.descendant(of: card, matching: find.text(text)),
        findsOneWidget,
      );
    }
    expect(find.text('Азиз'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Второй отзыв на ту же заявку не оставить.
    await tap(tester, find.byTooltip('Назад'));
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('Оставить отзыв'), findsNothing);
    expect(find.text('Отзыв отправлен'), findsOneWidget);

    await tap(tester, find.byTooltip('Назад'));
    await tap(tester, find.text('Главная'));
    expect(find.textContaining('23 отзыва'), findsOneWidget);
    expect(find.text('4,2'), findsOneWidget);
  });
}
