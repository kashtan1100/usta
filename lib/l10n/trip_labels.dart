import '../data/bookings.dart';
import '../models/booking.dart';
import '../models/travel.dart';
import '../models/travel_zone.dart';
import '../models/trip.dart';
import 'formats.dart';
import 'translations.dart';

/// Дорога мастера до клиента словами.
extension TripLabels on Translations {
  /// «≈ 5 км от вас, примерно 25 мин в пути».
  String tripText(Trip trip) => [
    this(trip.fromZone ? 'trip.fromZone' : 'booking.fromMe', {
      'distance': distance(trip.km),
    }),
    this('trip.about', {'time': workMinutes(trip.minutes)}),
  ].join(', ');

  /// В зоне адрес или за ней. null, если зоны нет или место неизвестно.
  String? zoneText(Booking booking) => switch (booking.travel) {
    Travel(level: TravelLevel.inside) => this('trip.inside'),
    Travel(level: TravelLevel.near) => this('trip.near'),
    Travel(level: TravelLevel.outside, :final beyondKm?) => this(
      'trip.outside',
      {'distance': kilometers(beyondKm.toDouble())},
    ),
    _ => null,
  };

  /// Дорога и зона в две строки, чтобы сравнить заявки и решить, ехать ли. null, если
  /// решать уже нечего или сказать нечего.
  String? tripNote(Booking booking) {
    if (!booking.toMe || !(booking.isWaiting || booking.isMoving)) return null;
    if (booking.place == null) return this('travel.unknown');
    final trip = myTrip(booking);
    final parts = [if (trip != null) tripText(trip), ?zoneText(booking)];
    return parts.isEmpty ? null : parts.join('\n');
  }
}
