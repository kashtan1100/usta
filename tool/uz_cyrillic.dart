import 'dart:convert';
import 'dart:io';

/// Собирает узбекскую кириллицу `uz_Cyrl.json` из латиницы `uz.json`:
///
/// ```
/// dart run tool/uz_cyrillic.dart
/// ```
///
/// Менять тексты нужно в `uz.json`. Слово получилось неправильно: добавить
/// его в [_words]. Тест напомнит, если файлы разошлись.
void main() {
  File('design/locales/uz_Cyrl.json').writeAsStringSync(
    cyrillicFile(File('design/locales/uz.json').readAsStringSync()),
  );
}

String cyrillicFile(String latin) {
  Object convert(Object value) => value is Map<String, dynamic>
      ? value.map((key, value) => MapEntry(key, convert(value as Object)))
      : toCyrillic(value as String);
  final json = convert(jsonDecode(latin) as Object);
  return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
}

/// Переменные, формы числа, ссылки, названия сервисов и форматов остаются как есть.
final _keep = RegExp(
  r'\{\w+, plural,|\bother(?= \{)|(?<!other )\{\w+\}|</?link>|Telegram|Google|JPEG|PNG',
);

/// Слова, где по буквам выходит неправильно: мягкий знак и «ц».
const _words = {
  'geolokatsiya': 'геолокация',
  'filtr': 'фильтр',
  'kafel': 'кафель',
  'kompyuter': 'компьютер',
  'mebel': 'мебель',
  'profil': 'профиль',
  'rol': 'роль',
};

const _letters = {
  'yo': 'ё', 'yu': 'ю', 'ya': 'я', 'ye': 'е', //
  'a': 'а', 'b': 'б', 'd': 'д', 'e': 'е', 'f': 'ф', 'g': 'г', 'h': 'ҳ',
  'i': 'и', 'j': 'ж', 'k': 'к', 'l': 'л', 'm': 'м', 'n': 'н', 'o': 'о',
  'p': 'п', 'q': 'қ', 'r': 'р', 's': 'с', 't': 'т', 'u': 'у', 'v': 'в',
  'x': 'х', 'y': 'й', 'z': 'з', 'ö': 'ў', 'ğ': 'ғ', 'ş': 'ш', 'ç': 'ч',
  '’': 'ъ',
};

final _latinWord = RegExp('[a-zöğşç’]+', caseSensitive: false);

String toCyrillic(String text) => text.splitMapJoin(
  _keep,
  onNonMatch: (part) =>
      part.replaceAllMapped(_latinWord, (match) => _word(match[0]!)),
);

String _word(String word) {
  final lower = word.toLowerCase();
  for (final MapEntry(key: latin, value: cyrillic) in _words.entries) {
    if (!lower.startsWith(latin)) continue;
    var start = word[0] == lower[0]
        ? cyrillic
        : cyrillic[0].toUpperCase() + cyrillic.substring(1);
    final ending = word.substring(latin.length);
    // Перед гласной мягкий знак не пишется: «профиль», но «профилим».
    if (ending.startsWith(RegExp('[aeiouö]'))) {
      start = start.replaceFirst(RegExp(r'ь$'), '');
    }
    return start + _spell(ending);
  }
  // «Е» в начале слова пишется «э».
  if (lower.startsWith('e')) {
    return (word[0] == 'e' ? 'э' : 'Э') + _spell(word.substring(1));
  }
  return _spell(word);
}

String _spell(String word) {
  final result = StringBuffer();
  for (var i = 0; i < word.length; i++) {
    final pair = word.substring(i, i + 2 > word.length ? i + 1 : i + 2);
    final isPair = pair.length == 2 && _letters.containsKey(pair.toLowerCase());
    final latin = isPair ? pair : word[i];
    final letter = _letters[latin.toLowerCase()];
    if (letter == null) throw FormatException('Нет буквы «$latin» в «$word»');
    result.write(
      latin[0] == latin[0].toLowerCase() ? letter : letter.toUpperCase(),
    );
    if (isPair) i++;
  }
  return '$result';
}
