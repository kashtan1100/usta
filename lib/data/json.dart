import 'package:latlong2/latlong.dart';

import '../models/call.dart';
import '../models/account.dart';
import '../models/bill.dart';
import '../models/booking.dart';
import '../models/chat.dart';
import '../models/earnings.dart';
import '../models/master.dart';
import '../models/master_form.dart';
import '../models/place.dart';
import '../models/rating.dart';
import '../models/reliability.dart';
import '../models/review.dart';
import '../models/schedule.dart';
import '../models/trade.dart';
import '../models/travel.dart';
import '../models/travel_zone.dart';
import '../models/user_role.dart';
import '../models/work.dart';

/// Ответы сервера в модели и обратно. Поля описаны в `server/lib`:
/// `masters.dart`, `account.dart`, `bookings.dart`, `reviews.dart`,
/// `places.dart`, `schedule.dart`, `zones.dart`, `travel.dart`, `chats.dart`,
/// `work_pay.dart`, `payments.dart`, `reliability.dart` и `earnings.dart`.
typedef Json = Map<String, dynamic>;

List<Master> mastersFromJson(dynamic json) => [
  for (final item in json as List) masterFromJson(item as Json),
];

Master masterFromJson(Json json) {
  final works = [for (final work in json['works'] as List) _work(work as Json)];
  final cover = json['cover'] as String;
  return Master(
    id: json['id'] as int,
    name: json['name'] as String,
    trades: _trades(json),
    rating: (json['rating'] as num?)?.toDouble(),
    district: json['districts'] as String,
    priceFrom: json['priceFrom'] as int,
    experience: _experience(json),
    reviewsCount: json['reviewsCount'] as int,
    about: json['about'] as String,
    // Пока работ нет, страницу мастера не открыть, и обложка не видна.
    cover: cover.isEmpty ? 'bathroom_cover' : cover,
    collections: _collections(works),
    works: works,
    reviews: [
      for (final review in json['reviews'] as List)
        reviewFromJson(review as Json),
    ],
    // Аккаунт, который запомнила прежняя версия приложения, этого не знает.
    stats: MasterStats(
      done: json['doneCount'] as int? ?? 0,
      onTime: json['onTime'] as int? ?? 0,
      late: json['late'] as int? ?? 0,
      noShow: json['noShow'] as int? ?? 0,
      noAnswer: json['noAnswer'] as int? ?? 0,
      openDisputes: json['openDisputes'] as int? ?? 0,
    ),
    searchWords: _strings(json['searchWords']),
    freeThisWeek: json['freeThisWeek'] as bool,
    point: _point(json['point']),
    zone: zoneFromJson(json),
    isPaused: json['paused'] as bool? ?? false,
    acceptsOf10: json['acceptsOf10'] as int?,
    listGroup: json['listGroup'] as int? ?? 0,
  );
}

/// Поля `zones`, `nearKm` и `onlyZone`: у мастера и в ответе `/me/zones`.
TravelZone zoneFromJson(Json json) => TravelZone(
  circles: [
    // Аккаунт, который запомнила прежняя версия приложения, зон не знает.
    for (final circle in json['zones'] as List? ?? const <dynamic>[])
      ZoneCircle(
        center: _point(circle)!,
        radiusKm: (circle['radiusKm'] as num).toDouble(),
      ),
  ],
  nearKm: (json['nearKm'] as num? ?? 0).toDouble(),
  isStrict: json['onlyZone'] as bool? ?? false,
);

Json zoneToJson(TravelZone zone) => {
  'zones': [
    for (final circle in zone.circles)
      {...pointToJson(circle.center), 'radiusKm': circle.radiusKm},
  ],
  'nearKm': zone.nearKm,
  'onlyZone': zone.isStrict,
};

ZoneLimits zoneLimitsFromJson(Json json) {
  final limits = json['limits'] as Json;
  double km(String key) => (limits[key] as num).toDouble();
  return ZoneLimits(
    circles: limits['zones'] as int,
    minKm: km('minKm'),
    maxKm: km('maxKm'),
    nearMaxKm: km('nearMaxKm'),
  );
}

Account accountFromJson(Json json) {
  final master = json['master'] as Json?;
  final providers = LoginProvider.values.asNameMap();
  return Account(
    id: json['id'] as int,
    role: UserRole.values.byName(json['role'] as String),
    name: json['name'] as String,
    logins: {
      for (final login in json['identities'] as List)
        ?providers[login['provider']]: login['display'] as String,
    },
    master: master == null ? null : masterFromJson(master),
    masterForm: master == null
        ? null
        : MasterForm(
            trades: _trades(master).toSet(),
            otherTrade: master['otherTrade'] as bool,
            experience: _experience(master),
            fullName: master['name'] as String,
            districts: master['districts'] as String,
            priceFrom: master['priceFrom'] as int,
            point: _point(master['point']),
          ),
  );
}

/// Только заполненная анкета (`isComplete`).
Json masterFormToJson(MasterForm form) => {
  'fullName': form.fullName.trim(),
  'trades': [for (final trade in form.trades) trade.name],
  'otherTrade': form.otherTrade,
  'experience': form.experience!.name,
  'districts': form.districts.trim(),
  'priceFrom': form.priceFrom,
  ...pointToJson(form.point),
};

List<Place> placesFromJson(dynamic json) => [
  for (final item in json as List)
    Place(
      id: item['id'] as int,
      title: item['title'] as String,
      address: item['address'] as String,
      details: item['details'] as String,
      point: _point(item),
    ),
];

Json placeToJson(Place place) => {
  'title': place.title,
  'address': place.address,
  'details': place.details,
  ...pointToJson(place.point),
};

Json pointToJson(LatLng? point) => {
  'lat': point?.latitude,
  'lng': point?.longitude,
};

LatLng? _point(dynamic json) => json == null || json['lat'] == null
    ? null
    : LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble());

Json workToJson(Work work) => {
  'title': work.title,
  'category': work.category,
  'image': work.image,
  'before': work.before,
  'morePhotos': work.morePhotos,
  'termHours': work.term.inHours,
  'price': work.price,
  'done': work.done,
};

/// Запись с незнакомым статусом (сервер новее приложения) пропускаем,
/// остальные показываем.
List<Booking> bookingsFromJson(dynamic json) => [
  for (final item in json as List)
    if (_status(item) != null) bookingFromJson(item as Json),
];

BookingStatus? _status(dynamic json) => json['status'] == 'no_show'
    ? BookingStatus.noShow
    : BookingStatus.values.asNameMap()[json['status']];

Booking bookingFromJson(Json json) {
  final work = json['work'] as Json?;
  final dispute = json['dispute'] as Json?;
  final review = json['review'] as Json?;
  final travel = json['travel'] as Json?;
  final bill = json['bill'] as Json?;
  final silence = json['silence'] as Json?;
  final toMe = json['side'] == 'master';
  return Booking(
    id: json['id'] as int,
    toMe: toMe,
    status: _status(json)!,
    autoAccepted: json['autoAccepted'] as bool,
    starts: DateTime.parse(json['startsAt'] as String),
    ends: DateTime.parse(json['endsAt'] as String),
    respondBy: DateTime.parse(json['respondBy'] as String),
    task: json['task'] as String,
    photos: _strings(json['photos']),
    address: json['address'] as String,
    point: _point(json['point']),
    area: _point(json['area']),
    masterId: json['masterId'] as int,
    masterName: json['masterName'] as String,
    clientId: json['clientId'] as int,
    clientName: json['clientName'] as String,
    arrivalCode: json['arrivalCode'] as String?,
    work: work == null ? null : _work(work),
    actions: {
      for (final action in BookingAction.values)
        if ((json['actions'] as List).contains(action.path)) action,
    },
    arrivedAt: _time(json['arrivedAt']),
    isLate: switch (json['arrival']) {
      'late' => true,
      'on_time' => false,
      _ => null,
    },
    finishedAt: _time(json['finishedAt']),
    arriveFrom: _time(json['arriveFrom']),
    onTimeUntil: _time(json['onTimeUntil']),
    noShowFrom: _time(json['noShowFrom']),
    disputeBy: _time(json['disputeBy']),
    reviewBy: _time(json['reviewBy']),
    dispute: dispute == null
        ? null
        : Dispute(
            reason: dispute['reason'] as String,
            masterWon: _masterWon(dispute['winner']),
          ),
    review: review == null ? null : reviewFromJson(review, isMine: !toMe),
    travel: travel == null ? null : _travel(travel),
    bill: bill == null ? null : _bill(bill),
    decline: json['declineCost'] == null
        ? null
        : AnswerCost(
            cost: (json['declineCost'] as num).toDouble(),
            level: _level(json['declineLevel']),
            pauseDays: json['declinePauseDays'] as int?,
          ),
    silence: silence == null
        ? null
        : (
            result: SilenceResult.values.asNameMap()[silence['result']],
            cost: AnswerCost(
              cost: (silence['cost'] as num).toDouble(),
              level: _level(silence['level']),
              pauseDays: silence['pauseDays'] as int?,
            ),
          ),
    phone: json['phone'] as String?,
    windowEnds: _time(json['windowEndsAt']),
    arriveAt: _time(json['arriveAt']),
    rivals: json['rivals'] as int? ?? 0,
    move: json['move'] == null
        ? null
        : _move(json['move'] as Json, masterTurn: json['turn'] == 'master'),
  );
}

Json visitTimeToJson(VisitTime visit) => {
  'hours': visit.hours,
  'arriveAt': ?visit.arriveAt,
};

Move _move(Json json, {required bool masterTurn}) => Move(
  reason: MoveReason.values.asNameMap()[json['reason']] ?? MoveReason.taken,
  silent: json['silent'] as bool,
  masterTurn: masterTurn,
  roundsLeft: json['roundsLeft'] as int? ?? 0,
  options: [
    for (final option in json['options'] as List? ?? const [])
      MoveOption(
        id: option['id'] as int,
        starts: DateTime.parse(option['startsAt'] as String),
        ends: DateTime.parse(option['endsAt'] as String),
        arriveAt: _time(option['arriveAt']),
        isFree: option['free'] as bool,
      ),
  ],
  suggested: [
    for (final time in json['suggested'] as List? ?? const [])
      (
        starts: DateTime.parse(time['startsAt'] as String),
        ends: DateTime.parse(time['endsAt'] as String),
      ),
  ],
);

TravelQuote travelQuoteFromJson(Json json) => TravelQuote(
  level: TravelLevel.values.asNameMap()[json['level']],
  distanceKm: json['distanceKm'] as int?,
  beyondKm: json['beyondKm'] as int?,
  suggestedPrice: json['suggestedPrice'] as int?,
  canPay: json['canPay'] as bool,
  onlyZone: json['onlyZone'] as bool? ?? false,
);

Travel _travel(Json json) => Travel(
  isNegotiable: json['negotiable'] as bool,
  agreed: json['agreed'] as bool,
  distanceKm: json['distanceKm'] as int?,
  beyondKm: json['beyondKm'] as int?,
  price: json['price'] as int?,
  offers: [
    for (final offer in json['offers'] as List)
      TravelOffer(
        byMaster: offer['side'] == 'master',
        price: offer['price'] as int,
        at: _time(offer['at'])!,
      ),
  ],
  offersLeft: json['offersLeft'] as int,
  suggestedPrice: json['suggestedPrice'] as int?,
  minPrice: json['minPrice'] as int?,
  maxPrice: json['maxPrice'] as int?,
  chargeOnAccept: json['chargeOnAccept'] as bool,
  payment: _payment(json['payment'] as Json?),
);

/// Незнакомое состояние (сервер новее приложения) не показываем.
Payment? _payment(Json? json) {
  final status = PaymentStatus.values.asNameMap()[json?['status']];
  return json == null || status == null
      ? null
      : Payment(
          status: status,
          amount: json['amount'] as int,
          isTest: json['isTest'] as bool,
          fee: json['fee'] as int?,
          payout: json['payout'] as int?,
          paidAt: _time(json['paidAt']),
          refundUntil: _time(json['refundUntil']),
          refundAt: _time(json['refundAt']),
        );
}

Bill _bill(Json json) {
  final problem = json['problem'] as Json?;
  final offers = [
    for (final offer in json['offers'] as List)
      BillOffer(
        byMaster: offer['side'] == 'master',
        price: offer['price'] as int,
        accepted: offer['accepted'] as bool,
        at: _time(offer['at'])!,
      ),
  ];
  return Bill(
    price: json['price'] as int?,
    accepted: json['accepted'] as bool,
    byMaster: offers.lastOrNull?.byMaster,
    masterTurn: switch (json['turn']) {
      'master' => true,
      'client' => false,
      _ => null,
    },
    offers: offers,
    offersLeft: json['offersLeft'] as int,
    minPrice: json['minPrice'] as int?,
    maxPrice: json['maxPrice'] as int?,
    openUntil: _time(json['openUntil']),
    payFrom: _time(json['payFrom']),
    payBy: _time(json['payBy']),
    isOverdue: json['overdue'] as bool,
    payment: _payment(json['payment'] as Json?),
    problem: problem == null
        ? null
        : WorkProblem(
            reason: problem['reason'] as String,
            masterWon: _masterWon(problem['winner']),
          ),
  );
}

/// Незнакомый уровень (сервер новее приложения) ничего не меняет.
ReliabilityLevel _level(dynamic name) =>
    ReliabilityLevel.values.asNameMap()[name] ?? ReliabilityLevel.ok;

Reliability reliabilityFromJson(Json json) {
  final next = json['next'] as Json?;
  const kinds = {
    'declined': ReliabilityKind.declined,
    'declined_far': ReliabilityKind.declinedFar,
    'silent': ReliabilityKind.silent,
    'no_show': ReliabilityKind.noShow,
  };
  return Reliability(
    level: _level(json['level']),
    points: (json['points'] as num).toDouble(),
    total: json['total'] as int,
    percent: json['percent'] as int,
    days: json['days'] as int,
    nextPauseDays: json['nextPauseDays'] as int,
    pausedUntil: _time(json['pausedUntil']),
    nextLevel: next == null ? null : _level(next['level']),
    declinesLeft: next?['declines'] as int?,
    levels: [
      for (final limit in json['levels'] as List)
        LevelLimit(
          level: _level(limit['level']),
          points: (limit['points'] as num).toDouble(),
          percent: limit['percent'] as int,
        ),
    ],
    acceptsOf10: json['acceptsOf10'] as int?,
    events: [
      for (final item in json['items'] as List)
        // Незнакомое событие показать нечем.
        if (kinds[item['kind']] case final kind?)
          ReliabilityEvent(
            bookingId: item['bookingId'] as int,
            kind: kind,
            points: (item['points'] as num).toDouble(),
            counted: item['counted'] as bool,
            sameClient: item['reason'] == 'sameClient',
            at: _time(item['at'])!,
            starts: _time(item['startsAt'])!,
            clientName: item['clientName'] as String,
            task: item['task'] as String,
          ),
    ],
  );
}

Earnings earningsFromJson(Json json) {
  MoneySum sum(String key) {
    final sum = json[key] as Json;
    return MoneySum(
      amount: sum['amount'] as int,
      fee: sum['fee'] as int,
      payout: sum['payout'] as int,
    );
  }

  return Earnings(
    earned: sum('earned'),
    waiting: sum('waiting'),
    feeBps: json['feeBps'] as int,
    canWithdraw: json['canWithdraw'] as bool,
  );
}

EarningItem earningItemFromJson(Json json) => EarningItem(
  bookingId: json['bookingId'] as int,
  starts: _time(json['startsAt'])!,
  clientName: json['clientName'] as String,
  task: json['task'] as String,
  travel: _payment(json['travel'] as Json?),
  work: _payment(json['work'] as Json?),
);

BookingMonth bookingMonthFromJson(Json json) => BookingMonth(
  items: bookingsFromJson(json['items']),
  first: json['first'] == null ? null : _day(json['first']),
  last: json['last'] == null ? null : _day(json['last']),
);

RatingEvent ratingEventFromJson(Json json) => RatingEvent(
  bookingId: json['bookingId'] as int,
  kind: json['kind'] as String,
  about: json['about'] as String,
  stars: (json['stars'] as num?)?.toDouble(),
  at: DateTime.parse(json['at'] as String),
  clientName: json['clientName'] as String,
  counted: json['counted'] as bool,
  disputed: json['disputed'] as bool,
  masterWon: _masterWon(json['winner']),
  delta: (json['delta'] as num?)?.toDouble(),
  multiplier: (json['multiplier'] as num?)?.toDouble(),
);

bool? _masterWon(dynamic winner) => winner == null ? null : winner == 'master';

DateTime? _time(dynamic text) =>
    text == null ? null : DateTime.parse(text as String);

FreeSlots freeSlotsFromJson(Json json) => FreeSlots(
  from: _day(json['from']),
  to: _day(json['to']),
  answerBy: DateTime.parse(json['answerBy'] as String),
  pausedUntil: _time(json['pausedUntil']),
  days: _windows(json['days']),
  busy: _windows(json['busy']),
  wanted: _counts(json['wanted']),
);

/// Часы начала окон по дням.
Map<DateTime, List<int>> _windows(dynamic json) => {
  for (final day in json as List? ?? const [])
    _day(day['day']): (day['hours'] as List).cast<int>(),
};

/// Сколько заявок на каждое окно.
Map<(DateTime, int), int> _counts(dynamic json) => {
  for (final item in json as List? ?? const [])
    (_day(item['day']), item['hour'] as int): item['count'] as int,
};

MasterSchedule scheduleFromJson(Json json) => MasterSchedule(
  from: _day(json['from']),
  to: _day(json['to']),
  hours: [
    for (final day in json['hours'] as List) (day as List).cast<int>().toSet(),
  ],
  daysOff: _strings(json['daysOff']).map(_day).toSet(),
  busyDays: _strings(json['bookedDays']).map(_day).toSet(),
  fullDays: _strings(json['fullDays']).map(_day).toSet(),
  waiting: _counts(json['waiting']),
  moved: json['moved'] as int? ?? 0,
);

/// «2027-01-05» это день без времени.
DateTime _day(dynamic text) => DateTime.parse('${text}T00:00:00Z');

Work _work(Json json) => Work(
  id: json['id'] as int,
  title: json['title'] as String,
  category: json['category'] as String,
  image: json['image'] as String,
  before: json['before'] as String?,
  morePhotos: _strings(json['morePhotos']),
  term: Duration(hours: json['termHours'] as int),
  price: json['price'] as int,
  place: json['place'] as String?,
  done: _strings(json['done']),
);

/// С [isMine] это отзыв самого вошедшего.
Review reviewFromJson(Json json, {bool isMine = false}) {
  final tags = ReviewTag.values.asNameMap();
  return Review(
    author: isMine ? null : json['author'] as String,
    stars: json['stars'] as int,
    text: json['text'] as String,
    tags: [for (final tag in _strings(json['tags'])) ?tags[tag]],
    photos: _strings(json['photos']),
    at: _time(json['at']),
    isPaid: json['paid'] as bool? ?? false,
    isLarge: json['large'] as bool? ?? false,
  );
}

Json reviewToJson(Review review) => {
  'stars': review.stars,
  'text': review.text,
  'tags': [for (final tag in review.tags) tag.name],
  'photos': review.photos,
};

/// Коллекции это работы с одинаковой категорией, сначала свежие.
List<WorkCollection> _collections(List<Work> works) {
  final groups = <String, List<Work>>{};
  for (final work in works) {
    groups.putIfAbsent(work.category, () => []).add(work);
  }
  return [
    for (final MapEntry(key: title, value: works) in groups.entries)
      WorkCollection(
        title: title,
        worksCount: works.length,
        images: [for (final work in works.take(3)) work.image],
      ),
  ];
}

/// Незнакомую профессию (сервер новее приложения) пропускаем.
List<Trade> _trades(Json json) {
  final known = Trade.values.asNameMap();
  return [for (final name in _strings(json['trades'])) ?known[name]]
    ..sort((a, b) => a.index - b.index);
}

Experience? _experience(Json json) =>
    Experience.values.asNameMap()[json['experience']];

List<String> _strings(dynamic json) => (json as List).cast<String>();

/// Переписка из `server/lib/chats.dart`.
ChatInfo chatFromJson(Json json) {
  final work = json['work'] as Json?;
  final toMe = json['side'] == 'master';
  final other = toMe ? 'client' : 'master';
  return ChatInfo(
    peer: ChatPeer(
      toMe: toMe,
      id: json['${other}Id'] as int,
      name: json['${other}Name'] as String,
    ),
    work: work == null ? null : _work(work),
    last: messageFromJson(json['last'] as Json),
    unread: json['unread'] as int,
  );
}

Message messageFromJson(Json json) => Message(
  id: json['id'] as int,
  key: json['key'] as String?,
  time: DateTime.parse(json['at'] as String).toLocal(),
  fromMe: json['mine'] as bool,
  text: json['text'] as String,
  photo: json['photo'] as String?,
  call: switch (json['call']) {
    {'status': final String status, 'seconds': final int seconds} => CallRecord(
      _callResult(status),
      Duration(seconds: seconds),
    ),
    _ => null,
  },
);

CallInfo callFromJson(Json json) {
  final status = json['status'] as String?;
  return CallInfo(
    id: json['id'] as int,
    peer: ChatPeer(
      toMe: json['side'] == 'master',
      id: json['peerId'] as int,
      name: json['peerName'] as String,
    ),
    state: CallState.values.byName(json['state'] as String),
    outgoing: json['outgoing'] as bool,
    result: status == null
        ? null
        : json['lost'] == true && status == 'done'
        ? CallResult.lost
        : _callResult(status),
    ice: [for (final item in json['ice'] as List) item as Json],
  );
}

/// Незнакомый итог (сервер новее приложения) считаем неудачей.
CallResult _callResult(String status) =>
    CallResult.values.asNameMap()[status] ?? CallResult.failed;
