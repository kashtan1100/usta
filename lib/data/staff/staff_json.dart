import 'package:latlong2/latlong.dart';

import '../../models/account.dart';
import '../../models/avatar.dart';
import '../../models/booking.dart';
import '../../models/chat.dart';
import '../../models/estimate.dart';
import '../../models/review.dart';
import '../../models/staff/log_entry.dart';
import '../../models/staff/person.dart';
import '../../models/staff/staff_booking.dart';
import '../../models/staff/staff_role.dart';
import '../../models/staff/staff_ticket.dart';
import '../../models/support.dart';
import '../../models/travel.dart';
import '../../models/travel_zone.dart';
import '../../models/user_role.dart';
import '../json.dart';

/// Ответы адресов `/staff/...` в модели. Поля описаны в `server/lib`:
/// `staff.dart`, `staff_people.dart`, `staff_bookings.dart`,
/// `staff_money.dart`, `blocks.dart` и `support.dart`.
///
/// Незнакомое значение (сервер новее приложения) становится null или
/// пропускается, остальное показываем.

DateTime _at(dynamic text) => DateTime.parse(text as String).toLocal();

DateTime? _atOrNull(dynamic text) => text == null ? null : _at(text);

List<String> _strings(dynamic json) => (json as List? ?? const []).cast();

T? _named<T extends Enum>(List<T> values, dynamic name) =>
    values.asNameMap()[name];

/// Каждый элемент списка через [read].
List<T> _list<T>(dynamic json, T Function(Json json) read) => [
  for (final item in json as List? ?? const []) read(item as Json),
];

LatLng? _point(dynamic json) => json == null || json['lat'] == null
    ? null
    : LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble());

StaffName? _staffName(dynamic json) => json == null
    ? null
    : (id: json['id'] as int, name: json['name'] as String? ?? '');

// ---------- Сотрудники и журнал ----------

StaffMe staffMeFromJson(Json json) {
  final limits = json['limits'] as Json?;
  return StaffMe(
    id: json['id'] as int,
    role: StaffRole.values.byName(json['role'] as String),
    name: json['name'] as String,
    limits: limits == null
        ? null
        : StaffLimits(
            refundMax: limits['refundMax'] as int,
            refundDayMax: limits['refundDayMax'] as int,
            refundDayLeft: limits['refundDayLeft'] as int,
            blockDays: limits['blockDays'] as int,
            viewsPerDay: limits['viewsPerDay'] as int,
            viewsLeft: limits['viewsLeft'] as int,
          ),
  );
}

StaffSummary staffSummaryFromJson(Json json) => StaffSummary(
  noShows: json['noShows'] as int,
  workProblems: json['workProblems'] as int,
  needHands: json['needHands'] as int,
  stuckPayments: json['stuckPayments'] as int,
  blocked: json['blocked'] as int,
  newTickets: json['newTickets'] as int,
  myUnread: json['myUnread'] as int,
);

List<StaffMember> staffMembersFromJson(dynamic json) => _list(
  json['items'],
  (json) => StaffMember(
    id: json['id'] as int,
    name: json['name'] as String,
    role: StaffRole.values.byName(json['role'] as String),
    since: _atOrNull(json['since']),
    openTickets: json['open'] as int? ?? 0,
  ),
);

LogEntry logEntryFromJson(Json json) => LogEntry(
  id: json['id'] as int,
  action: json['action'] as String,
  at: _at(json['at']),
  by: _staffName(json['by']),
  byRole: _named(StaffRole.values, json['by']?['role']),
  bookingId: json['bookingId'] as int?,
  userId: json['userId'] as int?,
  before: (json['before'] as Json?) ?? const {},
  after: (json['after'] as Json?) ?? const {},
  reason: json['reason'] as String? ?? '',
);

// ---------- Люди ----------

PersonRow personRowFromJson(Json json) => PersonRow(
  id: json['id'] as int,
  name: json['name'] as String,
  avatar: Avatar.parse(json['avatar'] as String?),
  masterName: json['masterName'] as String?,
  createdAt: _at(json['createdAt']),
  staff: _named(StaffRole.values, json['staff']),
  isBlocked: json['blocked'] as bool,
);

PersonRef _ref(dynamic json) => PersonRef(
  id: json['id'] as int,
  name: json['name'] as String? ?? '',
  avatar: Avatar.parse(json['avatar'] as String?),
  isBlocked: json['blocked'] as bool? ?? false,
);

/// Поле `logins` карточки и `identities` после просьбы показать.
List<PersonLogin> personLoginsFromJson(dynamic json) => [
  for (final login in json as List)
    if (_named(LoginProvider.values, login['provider']) case final provider?)
      (provider: provider, display: login['display'] as String),
];

Person personFromJson(Json json) {
  final master = json['master'] as Json?;
  final counts = json['counts'] as Json;
  return Person(
    id: json['id'] as int,
    name: json['name'] as String,
    role: _named(UserRole.values, json['role']),
    createdAt: _at(json['createdAt']),
    avatar: Avatar.parse(json['avatar'] as String?),
    isAvatarHidden: json['avatarHidden'] as bool,
    staff: _named(StaffRole.values, json['staff']),
    logins: personLoginsFromJson(json['logins']),
    block: json['blocked'] == null ? null : _block(json['blocked'] as Json),
    blocks: _list(json['blocks'], _block),
    counts: PersonCounts(
      asClient: counts['asClient'] as int,
      asMaster: counts['asMaster'] as int,
      disputes: counts['disputes'] as int,
      workProblems: counts['workProblems'] as int,
      lateCancels: counts['lateCancels'] as int,
      falseNoShows: counts['falseNoShows'] as int,
    ),
    master: master == null
        ? null
        : PersonMaster(
            fullName: master['fullName'] as String,
            trades: tradesFromJson(master),
            otherTrade: master['otherTrade'] as bool,
            experience: experienceFromJson(master),
            districts: master['districts'] as String,
            about: master['about'] as String,
            priceFrom: master['priceFrom'] as int,
            hourPrice: master['hourPrice'] as int?,
            rating: (master['rating'] as num?)?.toDouble(),
            reviews: master['reviews'] as int,
            level: levelFromJson(master['level']),
            pausedUntil: _atOrNull(master['pausedUntil']),
            acceptsOf10: master['acceptsOf10'] as int?,
            works: _list(master['works'], workFromJson),
          ),
    log: _list(json['log'], logEntryFromJson),
  );
}

PersonBlock _block(Json json) => PersonBlock(
  at: _at(json['at']),
  until: _atOrNull(json['until']),
  reason: json['reason'] as String,
  note: json['note'] as String? ?? '',
  isActive: json['active'] as bool,
  by: _staffName(json['by']),
  liftedAt: _atOrNull(json['liftedAt']),
  liftedBy: _staffName(json['liftedBy']),
  liftReason: json['liftReason'] as String? ?? '',
);

BlockPlan blockPlanFromJson(Json json) {
  List<BlockPlanItem> items(String key) => _list(
    json[key],
    (json) => BlockPlanItem(
      id: json['id'] as int,
      status: bookingStatusFromJson(json),
      task: json['task'] as String,
      startsAt: _at(json['startsAt']),
      peer: json['peer'] as String? ?? '',
      travel: json['travel'] as int,
      work: json['work'] as int,
    ),
  );
  return BlockPlan(
    cancelled: items('cancelled'),
    frozen: items('frozen'),
    needHands: items('needHands'),
    kept: items('kept'),
  );
}

// ---------- Заказы ----------

StaffBookingRow staffBookingRowFromJson(Json json) => StaffBookingRow(
  id: json['id'] as int,
  status: bookingStatusFromJson(json),
  startsAt: _at(json['startsAt']),
  task: json['task'] as String,
  client: _ref(json['client']),
  master: _ref(json['master']),
  isOwn: json['own'] as bool,
  issues: [
    for (final name in _strings(json['issues']))
      ?_named(BookingIssue.values, name),
  ],
);

DisputeRow disputeRowFromJson(Json json) => DisputeRow(
  bookingId: json['bookingId'] as int,
  task: json['own'] as bool ? '' : json['task'] as String,
  client: _ref(json['client']),
  master: _ref(json['master']),
  openedBy: _named(Actor.values, json['openedBy']) ?? Actor.system,
  at: _at(json['at']),
  amount: json['amount'] as int,
  reason: json['reason'] as String? ?? '',
  winner: _named(Winner.values, json['winner']),
  isOwn: json['own'] as bool,
);

StaffBooking staffBookingFromJson(Json json) {
  final travel = json['travel'] as Json;
  final dispute = json['dispute'] as Json?;
  final problem = json['workProblem'] as Json?;
  final review = json['review'] as Json?;
  return StaffBooking(
    id: json['id'] as int,
    status: bookingStatusFromJson(json),
    closedReason: _named(ClosedReason.values, json['closedReason']),
    task: json['task'] as String,
    photos: _strings(json['photos']),
    workTitle: json['work']?['title'] as String?,
    createdAt: _at(json['createdAt']),
    startsAt: _at(json['startsAt']),
    endsAt: _at(json['endsAt']),
    arrivedAt: _atOrNull(json['arrivedAt']),
    finishedAt: _atOrNull(json['finishedAt']),
    acceptBy: _atOrNull(json['acceptBy']),
    acceptedAt: _atOrNull(json['acceptedAt']),
    acceptedBy: switch (json['acceptedBy']) {
      null => null,
      'client' => Actor.client,
      'service' => Actor.staff,
      _ => Actor.system,
    },
    wrongCodes: json['wrongCodes'] as int,
    isReliabilityCounted: json['reliabilityCounted'] as bool,
    area: _point(json['area']),
    client: _ref(json['client']),
    master: _ref(json['master']),
    events: _list(
      json['events'],
      (json) => (
        kind: json['kind'] as String,
        actor: _named(Actor.values, json['actor']) ?? Actor.system,
        at: _at(json['at']),
      ),
    ),
    travelLevel: _named(TravelLevel.values, travel['level']),
    distanceKm: (travel['distanceKm'] as num?)?.round(),
    travelPrice: travel['price'] as int?,
    travelOffers: _list(
      travel['offers'],
      (json) => TravelOffer(
        byMaster: json['side'] == 'master',
        price: json['price'] as int,
        at: _at(json['at']),
      ),
    ),
    workOffers: _list(
      json['workOffers'],
      (json) => (
        byMaster: json['side'] == 'master',
        price: json['price'] as int,
        materials: json['materials'] as int? ?? 0,
        accepted: json['accepted'] as bool? ?? false,
        at: _at(json['at']),
      ),
    ),
    estimates: _list(
      json['estimates'],
      (json) => StaffEstimate(
        number: json['number'] as int,
        version: json['version'] as int,
        status: _named(EstimateStatus.values, json['status']),
        minutes: json['minutes'] as int,
        hourPrice: json['hourPrice'] as int?,
        labor: json['labor'] as int,
        materials: json['materials'] as int,
        works: _strings(json['works']),
        note: json['note'] as String? ?? '',
        answer: json['answer'] as String? ?? '',
        at: _at(json['at']),
      ),
    ),
    payments: _list(json['payments'], _payment),
    decisions: _list(
      json['decisions'],
      (json) => StaffDecision(
        kind: json['kind'] as String,
        paymentId: json['paymentId'] as int?,
        back: _parts(json),
        reason: json['reason'] as String,
        at: _at(json['at']),
        by: _staffName(json['by']),
      ),
    ),
    dispute: dispute == null
        ? null
        : StaffDispute(
            reason: dispute['reason'] as String,
            at: _at(dispute['at']),
            amount: dispute['amount'] as int,
            winner: _named(Winner.values, dispute['winner']),
            resolvedAt: _atOrNull(dispute['resolvedAt']),
          ),
    workProblem: problem == null
        ? null
        : StaffWorkProblem(
            reason: problem['reason'] as String? ?? '',
            openedBy: _named(Actor.values, problem['openedBy']) ?? Actor.system,
            at: _at(problem['at']),
            stake: _parts(problem),
            winner: _named(Winner.values, problem['winner']),
            resolvedAt: _atOrNull(problem['resolvedAt']),
          ),
    review: review == null
        ? null
        : (
            stars: review['stars'] as int,
            text: review['text'] as String,
            tags: [
              for (final tag in _strings(review['tags']))
                ?_named(ReviewTag.values, tag),
            ],
            photos: _strings(review['photos']),
            at: _at(review['at']),
            isHidden: review['hidden'] as bool,
          ),
    ratingEvents: _list(
      json['ratingEvents'],
      (json) => (
        id: json['id'] as int,
        kind: json['kind'] as String,
        isVoided: json['voided'] as bool,
        at: _at(json['at']),
      ),
    ),
    refundLeft: json['refundLeft'] as int?,
    actions: {
      for (final name in _strings(json['actions']))
        ?_named(StaffAction.values, name),
    },
    log: _list(json['log'], logEntryFromJson),
  );
}

MoneyParts _parts(Json json) => MoneyParts(
  labor: json['labor'] as int? ?? 0,
  materials: json['materials'] as int? ?? 0,
);

StaffPayment _payment(Json json) => StaffPayment(
  id: json['id'] as int,
  isTravel: json['kind'] == 'travel',
  status: _named(PaymentStatus.values, json['status']),
  amount: json['amount'] as int,
  labor: json['labor'] as int,
  materials: json['materials'] as int,
  returnedLabor: json['returnedLabor'] as int,
  returnedMaterials: json['returnedMaterials'] as int,
  fee: json['fee'] as int,
  feeBps: json['feeBps'] as int,
  canRefund: json['canRefund'] == null
      ? null
      : _parts(json['canRefund'] as Json),
  isTest: json['isTest'] as bool,
  createdAt: _at(json['createdAt']),
  refunds: _list(
    json['refunds'],
    (json) => (
      amount: json['amount'] as int,
      isDone: json['status'] == 'refunded',
      at: _at(json['at']),
    ),
  ),
);

StaffAddress staffAddressFromJson(Json json) =>
    (address: json['address'] as String, point: _point(json['point']));

PairMessage pairMessageFromJson(Json json) {
  final call = json['call'] as Json?;
  return PairMessage(
    byMaster: json['side'] == 'master',
    at: _at(json['at']),
    text: json['text'] as String,
    photo: json['photo'] as String?,
    isCall: call != null,
    callSeconds: call?['seconds'] as int? ?? 0,
  );
}

// ---------- Поддержка ----------

/// Сообщение обращения. Справа всё, что пишут сотрудники: имя над каждым
/// показывает, кто именно.
Message ticketMessageFromJson(Json json) => Message(
  id: json['id'] as int,
  key: json['key'] as String?,
  time: _at(json['at']),
  fromMe: json['from'] == 'staff',
  text: json['text'] as String,
  photo: json['photo'] as String?,
  author: json['author']?['name'] as String?,
  isInternal: json['internal'] as bool,
);

StaffTicketInfo staffTicketFromJson(Json json) {
  final booking = json['booking'] as Json?;
  return StaffTicketInfo(
    id: json['id'] as int,
    byMaster: json['side'] == 'master',
    topic: _topic(json['topic']),
    state: TicketState.values.byName(json['state'] as String),
    createdAt: _at(json['createdAt']),
    userId: json['user']['id'] as int,
    userName: json['user']['name'] as String,
    assignee: _staffName(json['assignee']),
    booking: booking == null
        ? null
        : StaffTicketBooking(
            id: booking['id'] as int,
            task: booking['task'] as String,
            startsAt: _at(booking['startsAt']),
            status: bookingStatusFromJson(booking),
          ),
    waitingSince: _atOrNull(json['waitingSince']),
    last: ticketMessageFromJson(json['last'] as Json),
    unread: json['unread'] as int,
  );
}

SupportTopic _topic(dynamic name) =>
    _named(SupportTopic.values, name) ?? SupportTopic.other;

TicketCounts ticketCountsFromJson(Json json) => (
  fresh: json['new'] as int,
  mine: json['mine'] as int,
  mineUnread: json['mineUnread'] as int,
);

TicketCase ticketCaseFromJson(Json json) => TicketCase(
  hasDispute: json['booking']?['openDispute'] as bool? ?? false,
  hasProblem: json['booking']?['openProblem'] as bool? ?? false,
  others: _list(
    json['others'],
    (json) => (
      id: json['id'] as int,
      topic: _topic(json['topic']),
      state: TicketState.values.byName(json['state'] as String),
      createdAt: _at(json['createdAt']),
    ),
  ),
  events: _list(
    json['events'],
    (json) => (
      kind: json['kind'] as String,
      by: json['by'] as String?,
      to: json['to'] as String?,
      at: _at(json['at']),
    ),
  ),
);
