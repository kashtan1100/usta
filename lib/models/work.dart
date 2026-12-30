/// Одна выполненная работа мастера.
class Work {
  const Work({
    required this.title,
    required this.category,
    required this.image,
    required this.term,
    required this.price,
  });

  final String title;
  final String category;
  final String image;
  final Duration term;
  final int price;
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
