import '../avatar.dart';
import '../account.dart';
import '../booking.dart';
import '../master_form.dart';
import '../reliability.dart';
import '../trade.dart';
import '../user_role.dart';
import '../work.dart';
import 'log_entry.dart';
import 'staff_role.dart';

/// Человек в списке и в заказе.
class PersonRef {
  const PersonRef({
    required this.id,
    required this.name,
    this.avatar,
    this.isBlocked = false,
  });

  final int id;

  /// Может быть пустым: при входе по номеру имя не спрашиваем.
  final String name;
  final Avatar? avatar;
  final bool isBlocked;
}

/// Строка поиска людей.
class PersonRow extends PersonRef {
  const PersonRow({
    required super.id,
    required super.name,
    super.avatar,
    super.isBlocked,
    required this.createdAt,
    this.masterName,
    this.staff,
  });

  final DateTime createdAt;

  /// Имя в анкете. null: он не мастер.
  final String? masterName;
  final StaffRole? staff;
}

/// Способ входа. [display] скрыт точками, пока его не открыли с причиной.
typedef PersonLogin = ({LoginProvider provider, String display});

/// Человек целиком, каким его видит сотрудник.
class Person {
  const Person({
    required this.id,
    required this.name,
    required this.role,
    required this.createdAt,
    this.avatar,
    this.isAvatarHidden = false,
    this.staff,
    this.logins = const [],
    this.block,
    this.blocks = const [],
    this.counts = const PersonCounts(),
    this.master,
    this.log = const [],
  });

  final int id;
  final String name;

  /// Кем пользуется приложением сейчас. null: не выбрал.
  final UserRole? role;
  final DateTime createdAt;
  final Avatar? avatar;

  /// Сервис снял его аватар: остальные видят букву.
  final bool isAvatarHidden;
  final StaffRole? staff;
  final List<PersonLogin> logins;

  /// Действует сейчас.
  final PersonBlock? block;

  /// Прошлые: сняты или кончились. Сначала новые.
  final List<PersonBlock> blocks;
  final PersonCounts counts;

  /// Он как мастер. null, пока нет анкеты.
  final PersonMaster? master;
  final List<LogEntry> log;
}

/// Сколько у человека заказов и неприятностей.
class PersonCounts {
  const PersonCounts({
    this.asClient = 0,
    this.asMaster = 0,
    this.disputes = 0,
    this.workProblems = 0,
    this.lateCancels = 0,
    this.falseNoShows = 0,
  });

  final int asClient;
  final int asMaster;
  final int disputes;
  final int workProblems;

  /// Клиент отменил, когда мастер уже ехал.
  final int lateCancels;

  /// Клиент сообщил о неявке, а мастер приходил.
  final int falseNoShows;
}

/// Блокировка. [until] null: без срока.
class PersonBlock {
  const PersonBlock({
    required this.at,
    required this.reason,
    required this.isActive,
    this.until,
    this.note = '',
    this.by,
    this.liftedAt,
    this.liftedBy,
    this.liftReason = '',
  });

  final DateTime at;
  final DateTime? until;

  /// Это читает сам человек.
  final String reason;

  /// Это видят только сотрудники.
  final String note;
  final bool isActive;
  final StaffName? by;

  /// Сняли раньше срока.
  final DateTime? liftedAt;
  final StaffName? liftedBy;
  final String liftReason;
}

/// Анкета и работы мастера, которые сотрудник может поправить.
class PersonMaster {
  const PersonMaster({
    required this.fullName,
    required this.trades,
    required this.otherTrade,
    required this.districts,
    required this.about,
    required this.priceFrom,
    required this.reviews,
    required this.level,
    this.experience,
    this.hourPrice,
    this.rating,
    this.pausedUntil,
    this.acceptsOf10,
    this.works = const [],
  });

  final String fullName;
  final List<Trade> trades;
  final bool otherTrade;
  final Experience? experience;
  final String districts;
  final String about;
  final int priceFrom;
  final int? hourPrice;
  final double? rating;
  final int reviews;
  final ReliabilityLevel level;
  final DateTime? pausedUntil;
  final int? acceptsOf10;

  /// Вместе со скрытыми: `work.hidden`.
  final List<Work> works;
}

/// Что станет с заказами человека, если его заблокировать.
class BlockPlan {
  const BlockPlan({
    this.cancelled = const [],
    this.frozen = const [],
    this.needHands = const [],
    this.kept = const [],
  });

  /// Отменятся, плата за проезд вернётся клиентам.
  final List<BlockPlanItem> cancelled;

  /// Деньги за работу остановятся.
  final List<BlockPlanItem> frozen;

  /// Решать придётся сотруднику.
  final List<BlockPlanItem> needHands;

  /// Останутся как есть.
  final List<BlockPlanItem> kept;

  bool get isEmpty =>
      cancelled.isEmpty && frozen.isEmpty && needHands.isEmpty && kept.isEmpty;
}

/// Один заказ из [BlockPlan].
class BlockPlanItem {
  const BlockPlanItem({
    required this.id,
    required this.task,
    required this.startsAt,
    required this.peer,
    this.status,
    this.travel = 0,
    this.work = 0,
  });

  final int id;
  final BookingStatus? status;
  final String task;
  final DateTime startsAt;

  /// Второй участник.
  final String peer;

  /// Сколько уже оплачено за проезд и за работу.
  final int travel;
  final int work;
}
