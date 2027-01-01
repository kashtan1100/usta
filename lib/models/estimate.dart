import 'move.dart';
import 'payment.dart';

/// Смета работы и дополнения к ней. Что с ней можно сделать сейчас, говорит
/// сервер: `booking.can(...)`. Сумму, комиссию и время тоже считает он.
class Estimates {
  const Estimates({
    this.main,
    this.extras = const [],
    this.history = const [],
    this.openId,
    this.masterTurn,
    this.versionsLeft = 0,
    this.extrasLeft = 0,
    this.agreed,
    this.isUnfinished = false,
    this.stopsAt,
    this.limits,
  });

  /// Последняя версия сметы. null: мастер её ещё не составил.
  final Estimate? main;

  /// Последние версии дополнений, по порядку.
  final List<Estimate> extras;

  /// Прошлые версии всего, по порядку.
  final List<Estimate> history;

  final int? openId;

  /// Чей ответ ждём: true мастера, false клиента, null ничей.
  final bool? masterTurn;

  /// Сколько раз мастер ещё может исправить то, что обсуждают.
  final int versionsLeft;

  /// Сколько дополнений ещё можно начать.
  final int extrasLeft;

  /// Всё согласованное вместе. null: ещё ни на чём не сошлись.
  final AgreedWork? agreed;

  /// Время по смете вышло, а мастер не закончил.
  final bool isUnfinished;

  /// Когда сервер сам остановит деньги, если мастер так и не закончит.
  final DateTime? stopsAt;

  /// Пределы для формы. Есть только у мастера, пока он работает.
  final EstimateLimits? limits;

  /// То, что обсуждают сейчас: смета или дополнение.
  Estimate? get open =>
      [?main, ...extras].where((item) => item.id == openId).firstOrNull;
}

enum EstimateStatus {
  /// Ждём ответа клиента.
  offered,

  /// Клиент попросил изменить, ждём новую версию.
  change,

  /// Мастер прислал следующую версию.
  replaced,
  declined,

  /// Никто не ответил вовремя.
  expired,

  /// Обсуждать стало незачем: работу закончили или остановили.
  cancelled,

  /// Работу закончили без согласия, дальше это обычный счёт.
  billed,

  /// Согласована и оплачена.
  approved,
}

/// Одна версия сметы или дополнения. Не меняется: правка это новая версия.
class Estimate {
  const Estimate({
    required this.id,
    required this.isMain,
    required this.version,
    required this.status,
    required this.minutes,
    required this.labor,
    required this.materials,
    required this.total,
    this.hourPrice,
    this.works = const [],
    this.note = '',
    this.isPaying = false,
    this.answerBy,
    this.answer = '',
    this.isTimeOk,
    this.suggested = const {},
    this.times = const [],
    this.payment,
    this.fee,
    this.payout,
  });

  final int id;

  /// false: дополнение.
  final bool isMain;
  final int version;
  final EstimateStatus status;
  final int minutes;

  /// Цена за час. null: работу оценили одной суммой.
  final int? hourPrice;
  final int labor;
  final int materials;

  /// Сколько заплатит клиент: работа и материалы.
  final int total;
  final List<String> works;
  final String note;

  /// Идёт списание: пока не кончится, ничего сделать нельзя.
  final bool isPaying;

  /// До какого времени ждём ответа.
  final DateTime? answerBy;

  /// Что клиент попросил изменить или почему отказался.
  final String answer;

  /// Хватит ли времени в календаре. null, если уже не обсуждают.
  final bool? isTimeOk;

  /// Мастеру, если время занял другой клиент: какие окна подойдут.
  final Map<DateTime, List<int>> suggested;

  /// Когда мастер работает.
  final List<MoveTime> times;

  /// Последняя попытка оплаты.
  final Payment? payment;

  /// Комиссия и сколько получит мастер. У клиента null.
  final int? fee;
  final int? payout;

  bool get isHourly => hourPrice != null;
}

/// Всё, на что согласился клиент: смета с дополнениями.
class AgreedWork {
  const AgreedWork({
    required this.labor,
    required this.materials,
    required this.total,
    required this.minutes,
    required this.times,
  });

  final int labor;
  final int materials;
  final int total;
  final int minutes;
  final List<MoveTime> times;
}

class EstimateLimits {
  const EstimateLimits({
    required this.minHourPrice,
    required this.maxHourPrice,
    required this.minTotal,
    required this.maxTotal,
    required this.stepMinutes,
    required this.maxMinutes,
    required this.maxWorks,
    this.hourPrice,
  });

  /// Цена за час из анкеты мастера.
  final int? hourPrice;
  final int minHourPrice;
  final int maxHourPrice;

  /// Пределы всей суммы, вместе с материалами.
  final int minTotal;
  final int maxTotal;
  final int stepMinutes;
  final int maxMinutes;
  final int maxWorks;
}

/// Что мастер заполнил в форме сметы или дополнения.
class EstimateForm {
  const EstimateForm({
    required this.isHourly,
    required this.minutes,
    this.hourPrice,
    this.labor,
    this.materials = 0,
    this.works = const [],
    this.note = '',
    this.times,
  });

  final bool isHourly;
  final int minutes;

  /// null: сервер возьмёт цену из анкеты.
  final int? hourPrice;

  /// Сумма за работу, если она одна на всё.
  final int? labor;
  final int materials;

  /// Для расчёта может быть пустым, для отправки нужен хотя бы один пункт.
  final List<String> works;
  final String note;

  /// Окна по дням, которые выбрал мастер. null: сервер возьмёт ближайшие.
  final Map<DateTime, List<int>>? times;
}

/// Расчёт формы на сервере. Ничего не сохраняет.
class EstimateQuote {
  const EstimateQuote({
    required this.labor,
    required this.materials,
    required this.total,
    required this.fee,
    required this.payout,
    required this.times,
    required this.isTimeOk,
    this.hourPrice,
    this.missingMinutes = 0,
    this.suggested = const {},
  });

  final int labor;
  final int materials;
  final int total;
  final int fee;
  final int payout;
  final int? hourPrice;
  final List<MoveTime> times;

  /// false: смету с таким временем не отправить. Мешает принятая запись,
  /// тогда есть [suggested], или не хватает [missingMinutes] в окнах мастера.
  final bool isTimeOk;
  final int missingMinutes;
  final Map<DateTime, List<int>> suggested;
}

enum AcceptanceState {
  /// Мастер закончил, клиент ещё не принял.
  waiting,
  accepted,

  /// Клиент сообщил о проблеме, деньги ждут решения.
  problem,

  /// Проблему решили.
  resolved,
}

/// Приняли ли законченную работу. Мастер получает деньги после приёмки.
class Acceptance {
  const Acceptance({
    required this.state,
    this.acceptBy,
    this.at,
    this.isAuto = false,
  });

  final AcceptanceState state;

  /// Когда примется само, если клиент промолчит. Проблема это останавливает.
  final DateTime? acceptBy;
  final DateTime? at;

  /// Клиент промолчал, и работа принялась сама.
  final bool isAuto;
}
