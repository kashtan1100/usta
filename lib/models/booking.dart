import 'schedule.dart';
import 'work.dart';

enum BookingStatus {
  /// Мастер ещё не ответил.
  pending,
  accepted,
  declined,
  cancelled,

  /// Мастер пришёл и назвал код клиента.
  working,
  done,
  noShow;

  /// Время мастера занято.
  bool get isActive => this == pending || this == accepted || this == working;
}

/// Запись к мастеру, какой её видит вошедший человек.
class Booking {
  const Booking({
    required this.id,
    required this.toMe,
    required this.status,
    required this.autoAccepted,
    required this.starts,
    required this.ends,
    required this.respondBy,
    required this.task,
    required this.address,
    required this.masterId,
    required this.masterName,
    required this.clientId,
    required this.clientName,
    this.photos = const [],
    this.arrivalCode,
    this.work,
  });

  final int id;

  /// true: записались ко мне, я мастер. false: записался я.
  final bool toMe;
  final BookingStatus status;

  /// Мастер не ответил вовремя, и запись подтвердилась сама.
  final bool autoAccepted;
  final DateTime starts;
  final DateTime ends;

  /// До какого времени мастер может ответить.
  final DateTime respondBy;
  final String task;

  /// Имена рисунков для `AppImage`.
  final List<String> photos;

  /// Пусто, если запись закрыта и мастеру адрес больше не нужен.
  final String address;
  final int masterId;
  final String masterName;
  final int clientId;

  /// Может быть пустым: при входе по номеру имя не спрашиваем.
  final String clientName;

  /// Клиент называет его мастеру на месте. У мастера всегда null.
  final String? arrivalCode;

  /// Работа из каталога, если просят «так же».
  final Work? work;

  DateTime get day => dayOf(starts);
  String get window => windowLabel(toTashkent(starts).hour);

  bool get isWaiting => status == BookingStatus.pending;

  /// Ещё впереди или идёт. Принятая, время которой прошло, уже нет.
  bool isCurrent(DateTime now) =>
      status == BookingStatus.working ||
      (status.isActive && now.isBefore(ends));

  bool canCancel(DateTime now) =>
      !toMe && status != BookingStatus.working && isCurrent(now);
}
