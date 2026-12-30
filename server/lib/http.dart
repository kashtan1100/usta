import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';

import 'db.dart';

/// Понятный отказ. [code] приложение переводит в текст (`error.<code>`).
class ApiError implements Exception {
  const ApiError(this.status, this.code);

  final int status;
  final String code;

  static const unauthorized = ApiError(401, 'unauthorized');
  static const notFound = ApiError(404, 'notFound');
  static const badRequest = ApiError(400, 'badRequest');
}

Response json(Object? body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body, toEncodable: _encode),
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Время уходит в UTC, приложение само переводит в местное.
Object? _encode(Object? value) =>
    value is DateTime ? value.toUtc().toIso8601String() : '$value';

const _maxBody = 1024 * 1024;

/// Тело запроса. Всё, что не объект JSON, это badRequest.
Future<Map<String, dynamic>> readJson(Request request) async {
  final bytes = <int>[];
  await for (final chunk in request.read()) {
    bytes.addAll(chunk);
    if (bytes.length > _maxBody) throw const ApiError(413, 'tooLarge');
  }
  try {
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  } catch (_) {
    throw ApiError.badRequest;
  }
}

/// Проверка полей: не то значение даёт 400, а не падение сервера.
extension Fields on Map<String, dynamic> {
  String text(String key, {int max = 200, bool required = true}) {
    final value = this[key];
    if (value == null && !required) return '';
    if (value is! String) throw ApiError.badRequest;
    final text = value.trim();
    if (text.length > max || (required && text.isEmpty)) {
      throw ApiError.badRequest;
    }
    return text;
  }

  int integer(String key, {int min = 0, int max = 2000000000}) {
    final value = this[key];
    if (value is! int || value < min || value > max) throw ApiError.badRequest;
    return value;
  }

  List<String> texts(String key, {int maxCount = 30, int max = 200}) {
    final value = this[key] ?? const <dynamic>[];
    if (value is! List || value.length > maxCount) throw ApiError.badRequest;
    return [
      for (final item in value)
        if (item is String && item.length <= max)
          item
        else
          throw ApiError.badRequest,
    ];
  }
}

String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

/// Кто прислал запрос. null, если не вошли.
Future<int?> userOf(Request request, Session db) async {
  final header = request.headers[HttpHeaders.authorizationHeader];
  if (header == null || !header.startsWith('Bearer ')) return null;
  final row = await db.row(
    'UPDATE sessions SET seen_at = now() WHERE token_hash = @hash '
    'RETURNING user_id',
    {'hash': hashToken(header.substring(7))},
  );
  return row?['user_id'] as int?;
}

/// То же, но без входа отвечает 401.
Future<int> requireUser(Request request, Session db) async =>
    await userOf(request, db) ?? (throw ApiError.unauthorized);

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
      } on ApiError catch (error) {
        response = json({'error': error.code}, status: error.status);
      } catch (error, stack) {
        // Подробности только в журнал сервера, наружу их не отдаём.
        stderr.writeln(
          '${request.method} /${request.url.path}: $error\n$stack',
        );
        response = json({'error': 'server'}, status: 500);
      }
      return response.change(headers: cors);
    };
