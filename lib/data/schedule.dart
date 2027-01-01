import 'dart:async';

import '../models/schedule.dart';
import 'api.dart';
import 'catalog.dart';
import 'json.dart';
import 'session.dart';

/// Свободное время мастеров и своё расписание. Считает и проверяет всё
/// сервер. При отказе бросают [ApiException].

/// 2027-01-05
String dayText(DateTime day) => day.toIso8601String().substring(0, 10);

/// Когда к мастеру можно записаться. Вход не нужен.
Future<FreeSlots> loadFreeSlots(int masterId) async => freeSlotsFromJson(
  await api.send('GET', '/masters/$masterId/slots') as Json,
);

/// То же для времени своей записи: видят оба участника, и на паузе тоже.
Future<FreeSlots> loadBookingSlots(int bookingId) async => freeSlotsFromJson(
  await session.request('GET', '/bookings/$bookingId/slots') as Json,
);

/// Расписание вошедшего мастера.
Future<MasterSchedule> loadSchedule() async =>
    scheduleFromJson(await session.request('GET', '/me/schedule') as Json);

Future<MasterSchedule> saveSchedule(MasterSchedule schedule) async {
  final json = await session.request('PUT', '/me/schedule', {
    'hours': [for (final day in schedule.hours) day.toList()..sort()],
    'daysOff': [for (final day in schedule.daysOff) dayText(day)],
  });
  // Фильтр «свободен на этой неделе» зависит от расписания.
  unawaited(catalog.load());
  return scheduleFromJson(json as Json);
}
