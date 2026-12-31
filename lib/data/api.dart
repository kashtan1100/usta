import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Все запросы к серверу идут отсюда. Тесты подменяют его своим.
Api api = Api();

/// Отказ сервера или обрыв связи. Текст: `t.error(...)`.
class ApiException implements Exception {
  const ApiException(this.code, {this.wait, this.left});

  /// До сервера не достучались.
  static const offline = 'offline';

  /// Сервер ответил непонятно.
  static const server = 'server';

  final String code;

  /// Сколько подождать, если просим слишком часто.
  final Duration? wait;

  /// Сколько попыток осталось.
  final int? left;

  @override
  String toString() => 'ApiException($code)';
}

class Api {
  Api({http.Client? client, String? url})
    : _client = client ?? http.Client(),
      _url = url ?? _defaultUrl;

  final http.Client _client;
  final String _url;

  String get url => _url;

  static const _timeout = Duration(seconds: 15);

  /// Другой адрес: `flutter run --dart-define=API_URL=http://...`.
  static String get _defaultUrl {
    const custom = String.fromEnvironment('API_URL');
    if (custom.isNotEmpty) return custom;
    // Для эмулятора Android этот компьютер не localhost, а 10.0.2.2.
    return !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8090'
        : 'http://localhost:8090';
  }

  /// Отвечает разобранным JSON. Всё остальное это [ApiException].
  Future<dynamic> send(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? token,
  }) async {
    final request = http.Request(method, Uri.parse('$_url$path'));
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on Exception {
      throw const ApiException(ApiException.offline);
    }

    final dynamic json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException(ApiException.server);
    }
    if (response.statusCode == 200) return json;
    if (json case {'error': final String code}) {
      final wait = json['wait'];
      throw ApiException(
        code,
        wait: wait is int ? Duration(seconds: wait) : null,
        left: json['left'] is int ? json['left'] as int : null,
      );
    }
    throw const ApiException(ApiException.server);
  }
}
