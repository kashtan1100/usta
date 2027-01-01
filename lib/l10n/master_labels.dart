import '../models/master.dart';
import 'translations.dart';

/// Подписи мастера, одинаковые на всех экранах.
extension MasterLabels on Translations {
  /// Профессии мастера словами.
  Iterable<String> masterTrades(Master master) =>
      master.trades.map((trade) => this(trade.labelKey));

  /// «Сантехник, Чиланзар»
  String masterInfo(Master master) =>
      [...masterTrades(master), master.district].join(', ');

  /// «9 лет», «1–3 года», «До года». null, если опыт не указан.
  String? masterExperience(Master master) {
    final years = master.experienceYears;
    if (years != null) return this('common.years', {'count': years});

    final experience = master.experience;
    final range = experience?.range;
    if (range == null) {
      return experience == null ? null : this(experience.labelKey!);
    }
    // Слово по последнему числу: «1–3 года», «4–8 лет».
    final last = int.parse(range.split('–').last);
    return '$range ${word('common.years', last)}';
  }
}
