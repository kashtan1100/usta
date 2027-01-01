import 'package:flutter/foundation.dart';

import 'api.dart';

/// Одна страница с сервера. [next] передать, чтобы получить следующую,
/// null: дальше ничего нет.
typedef ListPage<T> = ({List<T> items, Object? next});

/// Длинный список, который загружается частями. Показывать через `PagedView`.
/// Сразу загружает первую часть. Кто создал, тот и вызывает [dispose].
class PagedList<T> extends ChangeNotifier {
  PagedList(this._fetch) {
    more();
  }

  final Future<ListPage<T>> Function(Object? before) _fetch;

  final List<T> _items = [];
  List<T> get items => List.unmodifiable(_items);

  Object? _next;
  bool _started = false;
  bool _loading = false;
  bool _disposed = false;
  int _request = 0;
  ApiException? _error;

  bool get loading => _loading;

  /// Почему не загрузилась следующая часть. Прежние остаются в [items].
  ApiException? get error => _error;
  bool get hasMore => !_started || _next != null;

  /// Загружает следующую страницу.
  Future<void> more() async {
    if (_loading || !hasMore) return;
    final request = ++_request;
    _loading = true;
    _error = null;
    if (_items.isNotEmpty) notifyListeners();
    ListPage<T>? page;
    ApiException? error;
    try {
      page = await _fetch(_next);
    } on ApiException catch (failure) {
      error = failure;
    } catch (_) {
      error = const ApiException(ApiException.server);
    }
    if (_disposed || request != _request) return;
    _loading = false;
    _error = error;
    if (page != null) {
      _started = true;
      _items.addAll(page.items);
      _next = page.next;
    }
    notifyListeners();
  }

  /// С начала: сменили фильтр.
  Future<void> restart() {
    _request++;
    _items.clear();
    _next = null;
    _started = false;
    _loading = false;
    _error = null;
    notifyListeners();
    return more();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
