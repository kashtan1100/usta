import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'config.dart';
import 'db.dart';
import 'http.dart';
import 'photo.dart';
import 'schedule.dart';

/// Больше не принимаем. Приложение уменьшает фото само, запас для браузера.
const maxFileBytes = 10 * 1024 * 1024;

/// Фото людей. Загрузить может вошедший, открыть каждый, у кого есть имя
/// файла. Имя случайное, и сервер называет его только там, где это фото
/// и так показывают.
///
/// Загруженное сначала ничьё: через сутки его удалит [Files.clean]. Раздел,
/// который берёт фото себе, зовёт [Files.take], а когда оно больше не нужно,
/// [Files.release].
void addFileRoutes(Router router, Files files) {
  // Тело это сам файл, `kind` одно из имён PhotoKind.
  router.post('/files', (Request request) async {
    final kind = PhotoKind.values
        .asNameMap()[request.url.queryParameters['kind']];
    final user = await requireUser(
      request,
      files._db,
      allowBlocked: kind == PhotoKind.support,
    );
    if (kind == null) throw ApiError.badRequest;
    return json({'file': await files.add(user, kind, request)});
  });

  router.get('/files/<name|[0-9a-f]{32}>/<size|s|l>', (
    _,
    String name,
    String size,
  ) async {
    // Закрытые фото лежат отдельно, отсюда их не открыть.
    return Response.ok(
      await files.read(name, size),
      headers: {
        'content-type': 'image/jpeg',
        // Под этим именем картинка не поменяется никогда: у новой новое имя.
        'cache-control': 'private, max-age=31536000, immutable',
        'x-content-type-options': 'nosniff',
        // Ответ зависит от того, с какой страницы просят: см. apiMiddleware.
        'vary': 'origin',
      },
    );
  });
}

/// Фото людей: приём, хранение на диске и раздача.
class Files {
  Files(this._db, Config config, {this._clock = DateTime.now})
    : _folder = Directory(config.filesDir).absolute.path;

  final Pool<void> _db;
  final Clock _clock;
  final String _folder;

  /// Сколько фото обрабатываем сразу: каждое занимает ядро и память.
  static const _maxWorkers = 2;
  static const _maxWaiting = 20;
  int _workers = 0;
  final _queue = Queue<Completer<void>>();

  /// Имя прошло проверку адреса: чужой путь в него не вписать.
  File _file(String name, String size, {required bool isPrivate}) =>
      File(p.join(_folder, isPrivate ? _privateFolder : '', '$name-$size.jpg'));

  static const _privateFolder = 'private';

  /// Сама картинка. [isPrivate]: закрытая, можно ли её этому человеку,
  /// проверяет тот, кто спросил.
  Future<Uint8List> read(
    String name,
    String size, {
    bool isPrivate = false,
  }) async {
    try {
      return await _file(name, size, isPrivate: isPrivate).readAsBytes();
    } on FileSystemException {
      throw ApiError.notFound;
    }
  }

  /// Принимает фото и возвращает его имя.
  Future<String> add(int user, PhotoKind kind, Request request) async {
    final length = request.contentLength;
    if (length != null && length > maxFileBytes) throw _tooLarge;
    final name = await _reserve(user, kind);
    try {
      final sizes = await _inTurn(() async {
        final bytes = await _read(request);
        return _prepare(bytes, kind);
      });
      for (final MapEntry(:key, :value) in sizes.entries) {
        final file = _file(name, key, isPrivate: kind.isPrivate);
        await file.parent.create(recursive: true);
        await file.writeAsBytes(value, flush: true);
      }
    } catch (_) {
      await _delete(name, kind);
      rethrow;
    }
    return name;
  }

  static const _tooLarge = ApiError(413, 'photoTooBig');

  /// Занимает имя и считает загрузки за час. Неудачные тоже в счёт: сил
  /// у сервера они отнимают столько же.
  Future<String> _reserve(int user, PhotoKind kind) => _db.runTx((tx) async {
    // Две загрузки сразу не должны обе увидеть последнее свободное место.
    await tx.rows('SELECT 1 AS yes FROM users WHERE id = @id FOR UPDATE', {
      'id': user,
    });
    final now = _clock();
    final limit = (await Settings.load(tx))['uploads_per_hour'];
    final recent = await tx.rows(
      'SELECT created_at FROM files WHERE owner_id = @id '
      "AND created_at > @now::timestamptz - interval '1 hour' "
      'ORDER BY created_at DESC LIMIT @limit',
      {'id': user, 'now': now, 'limit': limit},
    );
    if (recent.length >= limit) {
      final free = (recent.last['created_at'] as DateTime).add(
        const Duration(hours: 1),
      );
      throw ApiError(429, 'tooManyPhotos', {
        'wait': max(1, free.difference(now).inSeconds),
      });
    }
    final random = Random.secure();
    final name = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await tx.rows(
      'INSERT INTO files (name, owner_id, kind, created_at, delete_after) '
      'VALUES (@name, @id, @kind, @now::timestamptz, '
      "@now::timestamptz + interval '1 day')",
      {'name': name, 'id': user, 'kind': kind.name, 'now': now},
    );
    return name;
  });

  /// Обработка фото занимает память, поэтому одновременно идёт немного,
  /// остальные ждут очереди.
  Future<T> _inTurn<T>(Future<T> Function() work) async {
    if (_workers == _maxWorkers) {
      if (_queue.length == _maxWaiting) throw const ApiError(503, 'server');
      final place = Completer<void>();
      _queue.add(place);
      await place.future;
    } else {
      _workers++;
    }
    try {
      return await work();
    } finally {
      // Место сразу переходит следующему.
      if (_queue.isEmpty) {
        _workers--;
      } else {
        _queue.removeFirst().complete();
      }
    }
  }

  /// Читает фото из запроса и следит за размером и временем.
  static Future<Uint8List> _read(Request request) async {
    final bytes = BytesBuilder(copy: false);
    // Присылают по капле: место в очереди надолго не занимать.
    final end = DateTime.now().add(const Duration(seconds: 60));
    try {
      await for (final chunk in request.read().timeout(
        const Duration(seconds: 15),
      )) {
        bytes.add(chunk);
        if (bytes.length > maxFileBytes) throw _tooLarge;
        if (DateTime.now().isAfter(end)) throw ApiError.badRequest;
      }
    } on TimeoutException {
      throw ApiError.badRequest;
    }
    return bytes.takeBytes();
  }

  // Отдельно от объекта: в другой изолят уйдут только байты.

  /// Проверяет фото и готовит его в двух размерах.
  static Future<Map<String, Uint8List>> _prepare(
    Uint8List bytes,
    PhotoKind kind,
  ) => Isolate.run(() => preparePhoto(bytes, kind));

  /// Фото [name] теперь показывают. Чужое, удалённое и другого вида взять
  /// нельзя.
  Future<void> take(
    TxSession tx,
    String name, {
    required int owner,
    required PhotoKind kind,
  }) async {
    final found = await tx.row(
      'UPDATE files SET delete_after = NULL WHERE name = @name '
      'AND owner_id = @owner AND kind = @kind AND deleted_at IS NULL '
      'AND (delete_after IS NULL OR delete_after > @now::timestamptz) '
      'RETURNING name',
      {'name': name, 'owner': owner, 'kind': kind.name, 'now': _clock()},
    );
    if (found == null) throw ApiError.notFound;
  }

  /// Фото больше нигде не показывают. Сам файл удалит [clean]: звать его,
  /// когда изменение уже сохранено.
  Future<void> release(TxSession tx, String name) => tx.rows(
    'UPDATE files SET delete_after = @now::timestamptz WHERE name = @name',
    {'name': name, 'now': _clock()},
  );

  /// Удаляет ненужные файлы. Не вышло (файл занят, сервер выключили):
  /// удалит в следующий раз.
  Future<void> clean() async {
    final now = _clock();
    final rows = await _db.rows(
      'SELECT name, kind FROM files WHERE deleted_at IS NULL '
      'AND delete_after <= @now::timestamptz',
      {'now': now},
    );
    for (final row in rows) {
      await _delete(
        row['name'] as String,
        PhotoKind.values.byName(row['kind'] as String),
      );
    }
    await _db.rows(
      'DELETE FROM files WHERE deleted_at IS NOT NULL '
      "AND created_at < @now::timestamptz - interval '1 day'",
      {'now': now},
    );
  }

  /// Удаляет оба размера с диска.
  Future<void> _delete(String name, PhotoKind kind) async {
    try {
      for (final size in const ['s', 'l']) {
        final file = _file(name, size, isPrivate: kind.isPrivate);
        if (await file.exists()) await file.delete();
      }
    } on FileSystemException catch (error) {
      stderr.writeln('Фото не удалилось: ${error.osError}');
      await _db.rows(
        'UPDATE files SET delete_after = @now::timestamptz WHERE name = @name',
        {'name': name, 'now': _clock()},
      );
      return;
    }
    await _db.rows(
      'UPDATE files SET deleted_at = @now::timestamptz WHERE name = @name',
      {'name': name, 'now': _clock()},
    );
  }

  /// Раз в час убирает загруженное, но не сохранённое.
  Timer watch() {
    Future<void> check() async {
      try {
        await clean();
      } catch (error) {
        stderr.writeln('Уборка фото: $error');
      }
    }

    unawaited(check());
    return Timer.periodic(const Duration(hours: 1), (_) => check());
  }
}
