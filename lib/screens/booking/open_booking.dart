import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../ui_kit/ui_kit.dart';
import 'booking_screen.dart';

/// Запись уже загружается: второе нажатие не откроет её дважды.
bool _isOpening = false;

/// Открывает запись, о которой известен только номер: из дохода, рейтинга,
/// надёжности. Не нашлась: говорит почему.
///
/// true: запись открывали и уже закрыли, там могли что-то поменять.
Future<bool> openBookingById(BuildContext context, int id) async {
  if (_isOpening) return false;
  _isOpening = true;
  final Booking booking;
  try {
    booking = await bookings.find(id);
  } on ApiException catch (error) {
    if (context.mounted) showAppMessage(context, context.t.error(error));
    return false;
  } finally {
    _isOpening = false;
  }
  if (!context.mounted) return false;
  await openScreen(context, BookingScreen(booking));
  return context.mounted;
}
