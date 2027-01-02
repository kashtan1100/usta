import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';

import 'db.dart';

/// Понятный отказ. [code] приложение переводит в текст (`error.<code>`).
class ApiError implements Exception {
  const ApiError(this.status, this.code, [this.details = const {}]);

  final int status;
  final String code;

  /// Что ещё нужно приложению: сколько секунд ждать.
  final Map<String, Object?> details;

  /// Ключа входа нет или он больше не действует. По `session` приложение
  /// отличает наш ответ от чужого: только тогда оно забывает вошедшего.
  static const unauthorized = ApiError(401, 'unauthorized', {
    'session': 'none',
  });
  static const notFound = ApiError(404, 'notFound');
  static const badRequest = ApiError(400, 'badRequest');
}

/// Ответ в JSON. Время пишем в UTC.
Response json(Object? body, {int status = 200}) => Response(
  status,
  body: jsonText(body),
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Текст JSON, время в нём такое же, как в ответах.
String jsonText(Object? body) => jsonEncode(body, toEncodable: _encode);

/// Время уходит в UTC, приложение само переводит в местное.
Object? _encode(Object? value) =>
    value is DateTime ? value.toUtc().toIso8601String() : '$value';

/// Тело запроса не больше мегабайта. Для фото свой предел.
const _maxBody = 1024 * 1024;

/// Тело запроса. Всё, что не объект JSON, это badRequest. С [optional] тела
/// может и не быть.
Future<Map<String, dynamic>> readJson(
  Request request, {
  bool optional = false,
}) async {
  final bytes = <int>[];
  await for (final chunk in request.read()) {
    bytes.addAll(chunk);
    if (bytes.length > _maxBody) throw const ApiError(413, 'tooLarge');
  }
  if (optional && bytes.isEmpty) return const {};
  try {
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  } catch (_) {
    throw ApiError.badRequest;
  }
}

/// Самый большой номер: дальше в приложении на JavaScript числа не точные.
const maxJsonId = 9007199254740991;

/// Проверка полей: не то значение даёт 400, а не падение сервера.
extension Fields on Map<String, dynamic> {
  /// Строка без пробелов по краям. Пустая подойдёт, только если она не
  /// [required].
  String text(String key, {int max = 200, bool required = true}) {
    final value = this[key];
    if (value == null && !required) return '';
    if (value is! String) throw ApiError.badRequest;
    final text = value.trim();
    // Нулевой символ PostgreSQL не принимает.
    if (text.length > max ||
        text.contains('\u0000') ||
        (required && text.isEmpty)) {
      throw ApiError.badRequest;
    }
    return text;
  }

  /// Одно из разрешённых значений.
  String oneOf(String key, Set<String> allowed) {
    final value = this[key];
    if (value is! String || !allowed.contains(value)) throw ApiError.badRequest;
    return value;
  }

  /// Да или нет, обязательно.
  bool flag(String key) {
    final value = this[key];
    return value is bool ? value : throw ApiError.badRequest;
  }

  /// Целое число в пределах.
  int integer(String key, {int min = 0, int max = 2000000000}) {
    final value = this[key];
    if (value is! int || value < min || value > max) throw ApiError.badRequest;
    return value;
  }

  /// Точка на карте из `lat` и `lng`. null, если её не отметили.
  ({double lat, double lng})? point() {
    final lat = this['lat'];
    final lng = this['lng'];
    if (lat == null && lng == null) return null;
    if (lat is! num || lng is! num || lat.abs() > 90 || lng.abs() > 180) {
      throw ApiError.badRequest;
    }
    return (lat: lat.toDouble(), lng: lng.toDouble());
  }

  /// Список строк. Нет поля: пустой.
  List<String> texts(String key, {int maxCount = 30, int max = 200}) {
    final value = this[key] ?? const <dynamic>[];
    if (value is! List || value.length > maxCount) throw ApiError.badRequest;
    return [
      for (final item in value)
        if (item is String && item.length <= max && !item.contains('\u0000'))
          item
        else
          throw ApiError.badRequest,
    ];
  }
}

/// Номер из строки запроса. null, если его нет.
int? queryId(Request request, String key) {
  final value = request.url.queryParameters[key];
  if (value == null) return null;
  return int.tryParse(value) ?? (throw ApiError.badRequest);
}

/// Сколько строк в одной странице списка. Запрашивать на одну больше.
const pageSize = 20;

/// Страница списка: `next` передать в `before`, null значит дальше пусто.
Row page(List<Row> rows, Object Function(Row last) cursor) {
  final items = rows.take(pageSize).toList();
  return {
    'items': items,
    'next': rows.length > pageSize ? cursor(items.last) : null,
  };
}

/// Страница переписки: внутри неё сначала старые. [isDescending]: база
/// отдала строки от новых к старым.
Row messagePage(List<Row> rows, {bool isDescending = true}) {
  final result = page(rows, (last) => last['id'] as int);
  final items = result['items'] as List<Row>;
  return {
    'items': isDescending ? items.reversed.toList() : items,
    'next': result['next'],
  };
}

/// В базе лежит только след ключа: украдут базу, а войти не смогут.
String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

/// След ключа из запроса. null, если его не прислали.
String? _tokenHash(Request request) {
  final header = request.headers[HttpHeaders.authorizationHeader];
  if (header == null || !header.startsWith('Bearer ')) return null;
  return hashToken(header.substring(7));
}

/// За что и до какого времени человек заблокирован. [until] null: бессрочно.
typedef Block = ({DateTime? until, String reason});

/// Кто вошёл по ключу и не заблокирован ли он.
typedef SignedIn = ({int id, Block? block});

/// Кто вошёл по этому ключу. null: вышли или ключ чужой. Блокировку проверяет
/// тот, кто спросил: обычно это [requireUser].
Future<SignedIn?> userByToken(String token, Session db, DateTime now) =>
    _userByHash(hashToken(token), db, now);

Future<SignedIn?> _userByHash(String hash, Session db, DateTime now) async {
  final row = await db.row(
    'UPDATE sessions SET seen_at = now() WHERE token_hash = @hash '
    'RETURNING user_id, current_block(user_id, @now::timestamptz) AS block',
    {'hash': hash, 'now': now},
  );
  return row == null
      ? null
      : (id: row['user_id'] as int, block: readBlock(row['block']));
}

/// Читает ответ функции `current_block`.
Block? readBlock(Object? value) => switch (value) {
  {'until': final String? until, 'reason': final String reason} => (
    until: until == null ? null : DateTime.parse(until),
    reason: reason,
  ),
  _ => null,
};

/// Кто прислал запрос. Не вошёл: 401. Заблокирован: 403 `blocked`.
///
/// [allowBlocked] только для того, что открыто и заблокированному: свой
/// аккаунт на чтение и поддержка.
Future<int> requireUser(
  Request request,
  Session db, {
  bool allowBlocked = false,
}) async {
  final hash = _tokenHash(request);
  final user = hash == null
      ? null
      : await _userByHash(hash, db, _nowOf(request));
  if (user == null) throw ApiError.unauthorized;
  final block = user.block;
  if (block != null && !allowBlocked) {
    throw ApiError(403, 'blocked', {
      'until': block.until,
      'reason': block.reason,
    });
  }
  return user.id;
}

/// Часы сервера из [apiMiddleware]: в тестах они свои.
DateTime _nowOf(Request request) => switch (request.context[_clockKey]) {
  final DateTime Function() clock => clock(),
  _ => DateTime.now(),
};

const _clockKey = 'usta.clock';

/// Этот ключ больше не действует. Остальные устройства остаются в аккаунте.
Future<void> signOut(Request request, Session db) => db.rows(
  'DELETE FROM sessions WHERE token_hash = @hash',
  {'hash': _tokenHash(request)},
);

/// Запрос со страницы чужого сайта. Приложение на телефоне origin не шлёт.
bool isForeign(Request request) {
  final origin = request.headers['origin'];
  return origin != null && !_local.hasMatch(origin);
}

/// Приложение, открытое в браузере на этом же компьютере.
final _local = RegExp(r'^http://(localhost|127\.0\.0\.1)(:\d+)?$');

/// Ошибки в JSON и доступ из браузера: приложение в Chrome открыто
/// на другом порту. Чужие сайты не пускаем. По [clock] решаем, не кончилась
/// ли блокировка.
Middleware apiMiddleware({DateTime Function() clock = DateTime.now}) =>
    (inner) => (request) async {
      final origin = request.headers['origin'];
      final cors = <String, String>{
        if (origin != null && _local.hasMatch(origin)) ...{
          'access-control-allow-origin': origin,
          'access-control-allow-headers': 'authorization, content-type',
          'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE',
          'vary': 'origin',
        },
      };
      if (request.method == 'OPTIONS') return Response(204, headers: cors);

      Response response;
      try {
        response = await inner(request.change(context: {_clockKey: clock}));
      } on HijackException {
        // Соединение звонков: дальше им занимается `calls.dart`.
        rethrow;
      } on ApiError catch (error) {
        response = json({
          'error': error.code,
          ...error.details,
        }, status: error.status);
      } catch (error, stack) {
        // Подробности только в журнал сервера, наружу их не отдаём.
        stderr.writeln(
          '${request.method} /${request.url.path}: $error\n$stack',
        );
        response = json({'error': 'server'}, status: 500);
      }
      return response.change(headers: cors);
    };
