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
  final Map<String, Object> details;

  static const unauthorized = ApiError(401, 'unauthorized');
  static const notFound = ApiError(404, 'notFound');
  static const badRequest = ApiError(400, 'badRequest');
}

/// Ответ в JSON. Время пишем в UTC.
Response json(Object? body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body, toEncodable: _encode),
  headers: {'content-type': 'application/json; charset=utf-8'},
);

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

/// В базе лежит только след ключа: украдут базу, а войти не смогут.
String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

/// След ключа из запроса. null, если его не прислали.
String? _tokenHash(Request request) {
  final header = request.headers[HttpHeaders.authorizationHeader];
  if (header == null || !header.startsWith('Bearer ')) return null;
  return hashToken(header.substring(7));
}

/// Кто прислал запрос. null, если не вошли.
Future<int?> userOf(Request request, Session db) async {
  final hash = _tokenHash(request);
  return hash == null ? null : _userByHash(hash, db);
}

/// То же по самому ключу: в соединении звонков заголовка нет.
Future<int?> userByToken(String token, Session db) =>
    _userByHash(hashToken(token), db);

/// Чей это ключ. null: вышли или ключ чужой.
Future<int?> _userByHash(String hash, Session db) async {
  final row = await db.row(
    'UPDATE sessions SET seen_at = now() WHERE token_hash = @hash '
    'RETURNING user_id',
    {'hash': hash},
  );
  return row?['user_id'] as int?;
}

/// То же, но без входа отвечает 401.
Future<int> requireUser(Request request, Session db) async =>
    await userOf(request, db) ?? (throw ApiError.unauthorized);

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
/// на другом порту. Чужие сайты не пускаем.
Middleware apiMiddleware() =>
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
        response = await inner(request);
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
