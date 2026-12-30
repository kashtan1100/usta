import '../models/account.dart';
import '../models/booking.dart';
import '../models/master.dart';
import '../models/master_form.dart';
import '../models/review.dart';
import '../models/schedule.dart';
import '../models/trade.dart';
import '../models/user_role.dart';
import '../models/work.dart';

/// Ответы сервера в модели и обратно. Поля описаны в `server/lib`:
/// `masters.dart`, `account.dart`, `bookings.dart` и `schedule.dart`.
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
      for (final review in json['reviews'] as List) _review(review as Json),
    ],
    searchWords: _strings(json['searchWords']),
    freeThisWeek: json['freeThisWeek'] as bool,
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
};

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

List<Booking> bookingsFromJson(dynamic json) => [
  for (final item in json as List) bookingFromJson(item as Json),
];

Booking bookingFromJson(Json json) {
  final work = json['work'] as Json?;
  return Booking(
    id: json['id'] as int,
    toMe: json['side'] == 'master',
    status: json['status'] == 'no_show'
        ? BookingStatus.noShow
        : BookingStatus.values.byName(json['status'] as String),
    autoAccepted: json['autoAccepted'] as bool,
    starts: DateTime.parse(json['startsAt'] as String),
    ends: DateTime.parse(json['endsAt'] as String),
    respondBy: DateTime.parse(json['respondBy'] as String),
    task: json['task'] as String,
    photos: _strings(json['photos']),
    address: json['address'] as String,
    masterId: json['masterId'] as int,
    masterName: json['masterName'] as String,
    clientId: json['clientId'] as int,
    clientName: json['clientName'] as String,
    arrivalCode: json['arrivalCode'] as String?,
    work: work == null ? null : _work(work),
  );
}

FreeSlots freeSlotsFromJson(Json json) => FreeSlots(
  from: _day(json['from']),
  to: _day(json['to']),
  answerBy: DateTime.parse(json['answerBy'] as String),
  days: {
    for (final day in json['days'] as List)
      _day(day['day']): (day['hours'] as List).cast<int>(),
  },
);

MasterSchedule scheduleFromJson(Json json) => MasterSchedule(
  from: _day(json['from']),
  to: _day(json['to']),
  hours: [
    for (final day in json['hours'] as List) (day as List).cast<int>().toSet(),
  ],
  daysOff: _strings(json['daysOff']).map(_day).toSet(),
  busyDays: {
    ..._strings(json['bookedDays']).map(_day),
    ..._strings(json['waitingDays']).map(_day),
  },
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

Review _review(Json json) {
  final tags = ReviewTag.values.asNameMap();
  return Review(
    author: json['author'] as String,
    stars: json['stars'] as int,
    text: json['text'] as String,
    tags: [for (final tag in _strings(json['tags'])) ?tags[tag]],
    photos: _strings(json['photos']),
  );
}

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
