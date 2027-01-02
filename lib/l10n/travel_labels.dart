import '../models/booking.dart';
import '../models/travel.dart';
import 'booking_labels.dart';
import 'formats.dart';
import 'translations.dart';

/// Договор о проезде и оплата словами, глазами вошедшего человека.
extension TravelLabels on Translations {
  /// «≈ 20 км, из них 12 км за пределами зоны». null, если точки нет.
  String? travelDistance(int? distance, int? beyond) =>
      distance == null || beyond == null || beyond == 0
      ? null
      : this('travel.distance', {
          'distance': this.distance(distance.toDouble()),
          'beyond': kilometers(beyond.toDouble()),
        });

  /// Одной строкой для карточки в списке: «Проезд: 50 000 сум, оплачено».
  /// null, если о проезде говорить нечего.
  String? travelNote(Booking booking) {
    final travel = booking.travel;
    if (travel == null || !travel.isNegotiable) return null;
    final payment = travel.payment;
    final price = travel.price;
    final String text;
    if (payment != null) {
      text =
          '${sum(payment.amount)}, '
          '${this('travel.${payment.status.name}Short')}';
    } else if (price == 0) {
      text = this('travel.free').toLowerCase();
    } else if (!booking.isWaiting) {
      return null;
    } else if (price != null) {
      text = sum(price);
    } else if (booking.toMe) {
      // Расстояние мастеру говорит дорога от него: `tripNote`.
      return travelEstimate(booking);
    } else {
      return travelDistance(travel.distanceKm, travel.beyondKm) ??
          this('travel.unknown');
    }
    return this('travel.note', {'text': text});
  }

  /// «Примерная плата за проезд: 70 000 сум». null, если цену уже назвали
  /// или платить не за что.
  String? travelEstimate(Booking booking) =>
      switch (booking.isWaiting ? booking.travel : null) {
        Travel(price: null, :final suggestedPrice?) =>
          '${this('travel.estimate')}: ${sum(suggestedPrice)}',
        _ => null,
      };

  /// Кто назвал последнюю цену.
  String offeredBy(TravelOffer offer, {required bool toMe}) => this(
    offer.byMaster == toMe
        ? 'travel.byMe'
        : offer.byMaster
        ? 'travel.byMaster'
        : 'travel.byClient',
  );

  /// Что сейчас с деньгами: заголовок и пояснения.
  (String, List<String>) paymentText(Booking booking, Payment payment) {
    final toMe = booking.toMe;
    final now = DateTime.now();
    final refundUntil = payment.refundUntil;
    final refundAt = payment.refundAt;
    final side = toMe ? 'ToMe' : 'Mine';
    return (
      this('travel.${payment.status.name}'),
      [
        ...switch (payment.status) {
          PaymentStatus.charging => [
            this(
              booking.isWaiting
                  ? 'travel.chargingHint'
                  : 'travel.chargingLate$side',
            ),
          ],
          PaymentStatus.failed => [
            this(
              booking.isWaiting ? 'travel.failed$side' : 'travel.failedClosed',
            ),
          ],
          PaymentStatus.paid => [
            if (refundUntil != null)
              payment.isRefundable(now)
                  ? this('travel.refundUntil$side', {
                      'time': deadline(refundUntil),
                    })
                  : this('travel.refundOver$side'),
            if (refundAt != null)
              this('travel.refundAt$side', {'time': deadline(refundAt)}),
            if (refundUntil != null)
              this(toMe ? 'travel.paidToMe' : 'travel.kept'),
          ],
          PaymentStatus.disputed => [this('travel.disputed$side')],
          PaymentStatus.released => [this('travel.released$side')],
          PaymentStatus.refunding => [this('travel.refunding$side')],
          PaymentStatus.refunded => [this('travel.refunded$side')],
        },
        // Вернули не всё: остаток у мастера.
        if (payment.returned > 0 &&
            payment.status != PaymentStatus.refunding &&
            payment.status != PaymentStatus.refunded)
          this('travel.returnedPart', {'price': sum(payment.returned)}),
        if (payment.isTest) this('travel.testHint'),
      ],
    );
  }
}
