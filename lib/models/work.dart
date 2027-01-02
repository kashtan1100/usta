import 'master.dart';

/// Одна выполненная работа мастера.
class Work {
  const Work({
    this.id,
    required this.title,
    required this.category,
    required this.image,
    required this.term,
    required this.price,
    this.place,
    required this.done,
    this.before,
    this.morePhotos = const [],
    this.hidden = false,
  });

  /// Номер на сервере. null у новой работы, которую ещё не выложили.
  final int? id;
  final String title;
  final String category;

  /// Фото результата.
  final String image;

  /// Фото до начала работы, есть не всегда.
  final String? before;

  /// Остальные фото.
  final List<String> morePhotos;
  final Duration term;
  final int price;

  /// Где делали: «Квартира на Чиланзаре, 4 м²». Мастер в форме этого не указывает.
  final String? place;

  /// Что сделано, по пунктам.
  final List<String> done;

  /// Сервис скрыл её от клиентов. Видит это только сам мастер.
  final bool hidden;
}

/// Коллекция: работы мастера одной категории. [images]: одна большая картинка и до двух маленьких.
class WorkCollection {
  const WorkCollection({
    required this.title,
    required this.worksCount,
    required this.images,
  });

  final String title;
  final int worksCount;
  final List<String> images;

  List<Work> worksOf(Master master) => [
    for (final work in master.works)
      if (work.category == title) work,
  ];
}
