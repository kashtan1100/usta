/// Все слова запроса есть в [texts], целиком или частью слова.
/// Регистр и «ё» не важны. Пустой запрос подходит ко всему.
bool matchesWords(String query, Iterable<String> texts) {
  final normalized = [for (final text in texts) _normalize(text)];
  return _normalize(query)
      .split(RegExp(r'\s+'))
      .every((word) => normalized.any((text) => text.contains(word)));
}

String _normalize(String text) =>
    text.trim().toLowerCase().replaceAll('ё', 'е');
