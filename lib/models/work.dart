/// Одна выполненная работа мастера.
class Work {
  const Work({
    required this.title,
    required this.category,
    required this.image,
    required this.term,
    required this.price,
    required this.place,
    required this.done,
    this.before,
  });

  final String title;
  final String category;

  /// Фото результата.
  final String image;

  /// Фото до начала работы, есть не всегда.
  final String? before;
  final Duration term;
  final int price;

  /// Где делали: «Квартира на Чиланзаре, 4 м²».
  final String place;

  /// Что сделано, по пунктам.
  final List<String> done;
}

/// Коллекция работ. [images]: одна большая картинка и две маленькие.
class WorkCollection {
  const WorkCollection({
    required this.title,
    required this.worksCount,
    required this.images,
  });

  final String title;
  final int worksCount;
  final List<String> images;
}
