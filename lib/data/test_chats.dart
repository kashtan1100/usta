import '../models/chat.dart';
import 'test_data.dart';

/// Тестовые переписки вместо сервера, с мастерами из [testMasters].
/// С Жасуром переписки нет: на нём видно, как начинается новая.
///
/// Время считается от [now], чтобы сообщения не оказались в будущем.
List<Chat> testChats(DateTime now) {
  DateTime ago({int hours = 0, int minutes = 0}) =>
      now.subtract(Duration(hours: hours, minutes: minutes));
  DateTime yesterday(int hour, int minute) =>
      DateTime(now.year, now.month, now.day - 1, hour, minute);

  final [alisher, bakhtiyor, dilshod, ...] = testMasters;
  return [
    Chat(
      master: alisher,
      work: alisher.works.first,
      unread: 2,
      messages: [
        TextMessage(
          'Здравствуйте! Хочу такую же ванную, у нас 5 м².',
          time: ago(minutes: 14),
          fromMe: true,
        ),
        PhotoMessage('before', time: ago(minutes: 13), fromMe: true),
        TextMessage(
          'Здравствуйте! Сделаю. Трубы лучше поменять сразу.',
          time: ago(minutes: 6),
          fromMe: false,
        ),
        TextMessage(
          'Приеду на замер, это бесплатно. Завтра в 10:00 подойдёт?',
          time: ago(minutes: 2),
          fromMe: false,
        ),
      ],
    ),
    Chat(
      master: bakhtiyor,
      work: bakhtiyor.works.first,
      messages: [
        TextMessage(
          'Добрый день! Как дела со щитком?',
          time: ago(hours: 2, minutes: 40),
          fromMe: true,
        ),
        PhotoMessage('panel', time: ago(hours: 2, minutes: 29), fromMe: false),
        TextMessage(
          'Щиток готов, фото отправил',
          time: ago(hours: 2, minutes: 27),
          fromMe: false,
        ),
      ],
    ),
    Chat(
      master: dilshod,
      messages: [
        TextMessage(
          'Здравствуйте! Когда сможете посмотреть душевую?',
          time: yesterday(18, 5),
          fromMe: true,
        ),
        TextMessage(
          'Здравствуйте! Позвоните, обсудим.',
          time: yesterday(18, 20),
          fromMe: false,
        ),
        CallMessage(
          const Duration(minutes: 3, seconds: 12),
          time: yesterday(18, 31),
          fromMe: true,
        ),
      ],
    ),
  ];
}
