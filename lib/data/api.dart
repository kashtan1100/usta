import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Все запросы к серверу идут отсюда. Тесты подменяют его своим.
Api api = Api();

/// Отказ сервера или обрыв связи. Текст: `t.error(...)`.
class ApiException implements Exception {
  const ApiException(
    this.code, {
    this.wait,
    this.left,
    this.min,
    this.max,
    this.until,
    this.bookingId,
    this.labor,
    this.materials,
    this.name,
    this.isSignedOut = false,
  });

  /// До сервера не достучались.
  static const offline = 'offline';

  /// Сервер ответил непонятно.
  static const server = 'server';

  final String code;

  /// Сколько подождать, если просим слишком часто.
  final Duration? wait;

  /// Сколько попыток осталось.
  final int? left;

  /// Пределы, если число не подошло.
  final int? min;
  final int? max;

  /// До какого времени нельзя: `masterPaused`.
  final DateTime? until;

  /// Какая запись мешает: `unpaidWork`.
  final int? bookingId;

  /// Сколько ещё можно вернуть за работу и за материалы: `refundTooMuch`.
  final int? labor;
  final int? materials;

  /// Кто из сотрудников успел раньше: `ticketTaken`.
  final String? name;

  /// Наш сервер точно сказал: такого ключа входа больше нет. Одного кода
  /// `unauthorized` мало, так отвечают и чужие программы на этом же адресе.
  final bool isSignedOut;

  @override
  String toString() => 'ApiException($code)';
}

/// Запросы к серверу. Отказ и обрыв связи бросают [ApiException].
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
  }) {
    final request = http.Request(method, Uri.parse('$_url$path'));
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    return _send(request, _timeout);
  }

  /// Отправляет сам файл, без JSON вокруг. На мобильном интернете это долго.
  Future<dynamic> sendFile(String path, Uint8List bytes, {String? token}) {
    final request = http.Request('POST', Uri.parse('$_url$path'))
      ..headers['content-type'] = 'application/octet-stream'
      ..bodyBytes = bytes;
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    return _send(request, const Duration(seconds: 90));
  }

  /// Отправляет и разбирает ответ.
  Future<dynamic> _send(http.Request request, Duration timeout) async {
    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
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
        left: _int(json['left']),
        min: _int(json['min']),
        max: _int(json['max']),
        until: DateTime.tryParse('${json['until']}'),
        bookingId: _int(json['bookingId']),
        labor: _int(json['labor']),
        materials: _int(json['materials']),
        name: json['name'] is String ? json['name'] as String : null,
        isSignedOut:
            response.statusCode == 401 &&
            code == 'unauthorized' &&
            json['session'] == 'none',
      );
    }
    throw const ApiException(ApiException.server);
  }

  static int? _int(dynamic value) => value is int ? value : null;
}
