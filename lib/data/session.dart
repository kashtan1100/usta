import 'package:flutter/foundation.dart';

import '../models/master.dart';
import '../models/master_form.dart';
import '../models/user_role.dart';
import '../models/work.dart';

/// Кто вошёл, в какой роли, анкета и работы мастера.
/// Живёт в памяти: после перезапуска всё пусто.
final session = Session();

class Session extends ChangeNotifier {
  /// Не совпадает с id тестовых мастеров.
  static const _ownId = 999;

  /// null, пока роль не выбрали. Каталог работает и без неё.
  UserRole? role;

  /// Номер, который подтвердили кодом: 9 цифр после +998.
  /// Показывать через `t.phone(...)`. null, если не входили.
  String? phone;

  /// Анкета мастера, сохраняется по ходу заполнения.
  MasterForm get masterForm => _masterForm;
  MasterForm _masterForm = const MasterForm();
  set masterForm(MasterForm form) {
    _masterForm = form;
    notifyListeners();
  }

  /// Работы вошедшего мастера, сначала новые.
  List<Work> get works => List.unmodifiable(_works);
  final _works = <Work>[];

  bool get isSignedIn => phone != null;

  /// Вошёл мастер с заполненной анкетой: у него есть кабинет.
  bool get isMasterReady =>
      isSignedIn && role == UserRole.master && masterForm.isComplete;

  void publishWork(Work work) {
    _works.insert(0, work);
    notifyListeners();
  }

  /// Вошедший мастер в том виде, в каком его видят клиенты.
  /// null, пока анкета не заполнена. Рейтинга и отзывов у нового мастера нет.
  Master? get ownMaster {
    final form = masterForm;
    if (!isSignedIn || !form.isComplete) return null;

    final collections = <String, List<Work>>{};
    for (final work in _works) {
      collections.putIfAbsent(work.category, () => []).add(work);
    }
    return Master(
      id: _ownId,
      name: form.fullName.trim(),
      trades: form.trades.toList()..sort((a, b) => a.index - b.index),
      rating: null,
      district: form.districts.trim(),
      priceFrom: form.priceFrom!,
      experience: form.experience,
      reviewsCount: 0,
      about: '',
      // Без работ страницу мастера не открыть, и обложка не видна.
      cover: _works.isEmpty ? 'bathroom_cover' : _works.first.image,
      collections: [
        for (final MapEntry(key: title, value: works) in collections.entries)
          WorkCollection(
            title: title,
            worksCount: works.length,
            images: [for (final work in works.take(3)) work.image],
          ),
      ],
      works: works,
      reviews: const [],
    );
  }

  /// Это страница самого вошедшего мастера: себе не звонят, не пишут
  /// и заявок не отправляют.
  bool isOwn(Master master) => master.id == ownMaster?.id;

  void signOut() {
    role = null;
    phone = null;
    _works.clear();
    masterForm = const MasterForm();
  }
}
