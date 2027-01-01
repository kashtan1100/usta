/// Все слова запроса есть в [texts], целиком или частью слова.
/// Регистр, «ё» и вид узбекских букв не важны: «eşik», «eshik» одно и то же. Пустой запрос подходит ко всему.
bool matchesWords(String query, Iterable<String> texts) {
  final normalized = [for (final text in texts) _normalize(text)];
  return _normalize(query)
      .split(RegExp(r'\s+'))
      .every((word) => normalized.any((text) => text.contains(word)));
}

/// Одинаковые на вид буквы сводит к одной, чтобы поиск их не различал.
String _normalize(String text) => _same.entries.fold(
  text.trim().toLowerCase(),
  (text, pair) => text.replaceAll(pair.key, pair.value),
);

/// Не у всех на клавиатуре есть новые узбекские буквы.
final _same = {
  'ё': 'е',
  'ş': 'sh',
  'ç': 'ch',
  'ö': 'o',
  'ğ': 'g',
  RegExp("['‘’ʻʼ`]"): '',
};
