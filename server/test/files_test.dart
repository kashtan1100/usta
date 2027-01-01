import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:usta_server/config.dart';
import 'package:usta_server/db.dart';
import 'package:usta_server/files.dart';
import 'package:usta_server/server.dart';

import 'helpers.dart';

/// Картинка, у которой левая половина красная, правая синяя.
Image twoColors(int width, int height) {
  final image = Image(width: width, height: height);
  for (final pixel in image) {
    final isLeft = pixel.x < width / 2;
    pixel.setRgb(isLeft ? 220 : 20, 20, isLeft ? 20 : 220);
  }
  return image;
}

bool isRed(Pixel pixel) => pixel.r > 150 && pixel.b < 100;
bool isBlue(Pixel pixel) => pixel.b > 150 && pixel.r < 100;

/// Сумма блока PNG.
int _crc(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}

bool has(List<int> bytes, String text) => latin1.decode(bytes).contains(text);

void main() {
  late Pool<void> db;
  late Directory folder;
  late Handler handler;
  late Files files;
  late TestClient client;
  late TestClient master;
  late TestClient stranger;
  var now = DateTime.now();

  setUpAll(() async {
    db = await openTestDatabase();
    folder = await Directory.systemTemp.createTemp('usta_files_test');
    final config = Config.load(
      overrides: {'DEV': 'true', 'FILES_DIR': folder.path},
    );
    files = Files(db, config, clock: () => now);
    handler = createHandler(db, config, files: files, clock: () => now);
    client = TestClient(handler);
    master = TestClient(handler);
    stranger = TestClient(handler);
    await client.signIn('901110001');
    await master.signIn('901110002', role: 'master');
    await stranger.signIn('901110003', role: 'master');
    for (final (who, name) in [(master, 'Мастер'), (stranger, 'Чужой')]) {
      await who.ok('PUT', '/me/master', {
        'fullName': name,
        'trades': ['plumber'],
        'otherTrade': false,
        'experience': 'from1to3',
        'districts': 'Чиланзар',
        'priceFrom': 100000,
      });
    }
  });
  tearDownAll(() async {
    await db.close();
    await folder.delete(recursive: true);
  });
  setUp(() async {
    now = now.add(const Duration(hours: 2));
  });

  Future<(int, Map<String, dynamic>)> upload(
    TestClient who,
    List<int> bytes, {
    String kind = 'avatar',
    Map<String, String> headers = const {},
  }) async {
    final response = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost:8090/files?kind=$kind'),
        headers: {
          if (who.token != null) 'authorization': 'Bearer ${who.token}',
          ...headers,
        },
        body: bytes,
      ),
    );
    return (
      response.statusCode,
      jsonDecode(await response.readAsString()) as Map<String, dynamic>,
    );
  }

  Future<String> uploaded(
    TestClient who, {
    List<int>? bytes,
    String kind = 'avatar',
  }) async {
    final (status, json) = await upload(
      who,
      bytes ?? encodeJpg(twoColors(64, 64)),
      kind: kind,
    );
    expect(status, 200, reason: '$json');
    return json['file'] as String;
  }

  Future<Response> open(String path, {String? origin}) async => handler(
    Request(
      'GET',
      Uri.parse('http://localhost:8090$path'),
      headers: {'origin': ?origin},
    ),
  );

  Future<Image> opened(String name, [String size = 'l']) async {
    final response = await open('/files/$name/$size');
    expect(response.statusCode, 200);
    final bytes = await response.read().expand((chunk) => chunk).toList();
    return decodeJpg(Uint8List.fromList(bytes))!;
  }

  int count() => folder.listSync().length;

  test('ставят, меняют и убирают, старый файл пропадает', () async {
    final first = await uploaded(client);
    var me = await client.ok('PUT', '/me/avatar', {'file': first});
    expect(me['avatar'], first);
    expect((await client.ok('GET', '/me'))['avatar'], first);

    // Ответ потерялся, приложение повторило.
    await client.ok('PUT', '/me/avatar', {'file': first});
    await opened(first);

    final second = await uploaded(client);
    await client.ok('PUT', '/me/avatar', {'file': second});
    expect((await open('/files/$first/s')).statusCode, 404);
    await opened(second);

    me = await client.ok('PUT', '/me/avatar', {'preset': 'cat'});
    expect(me['avatar'], 'preset/cat');
    expect((await open('/files/$second/l')).statusCode, 404);

    me = await client.ok('DELETE', '/me/avatar');
    expect(me['avatar'], isNull);
    expect(count(), 0);
    expect(
      await client.fail('PUT', '/me/avatar', {'preset': 'nobody'}),
      'badRequest',
    );
    expect(await client.fail('PUT', '/me/avatar', {}), 'badRequest');
  });

  test('чужое, удалённое и другого вида себе не поставить', () async {
    final name = await uploaded(client);
    expect(await master.fail('PUT', '/me/avatar', {'file': name}), 'notFound');
    final photo = await uploaded(client, kind: 'photo');
    expect(await client.fail('PUT', '/me/avatar', {'file': photo}), 'notFound');
    expect(
      await client.fail('PUT', '/me/avatar', {'file': '../../.env'}),
      'notFound',
    );
    await client.ok('PUT', '/me/avatar', {'file': name});
    await client.ok('DELETE', '/me/avatar');
    expect(await client.fail('PUT', '/me/avatar', {'file': name}), 'notFound');
  });

  test('без входа не загрузить, вид обязателен', () async {
    final guest = TestClient(handler);
    final jpg = encodeJpg(twoColors(8, 8));
    expect((await upload(guest, jpg)).$1, 401);
    expect((await upload(client, jpg, kind: 'passport')).$1, 400);
  });

  test('принимаем только настоящие фото', () async {
    final before = count();
    for (final bytes in [
      utf8.encode('<svg onload="alert(1)"></svg>'),
      utf8.encode('GIF89a и что-то ещё'),
      encodeGif(twoColors(8, 8)),
      encodeBmp(twoColors(8, 8)),
      // Начало как у JPEG, дальше мусор.
      [0xff, 0xd8, 0xff, 0xe0, ...List.filled(500, 7)],
      <int>[],
    ]) {
      final (status, json) = await upload(
        client,
        bytes,
        headers: {'content-type': 'image/jpeg'},
      );
      expect((status, json['error']), (415, 'notPhoto'));
    }
    expect(count(), before);
  });

  test('слишком большое отклоняем', () async {
    final (status, json) = await upload(client, Uint8List(maxFileBytes + 1));
    expect((status, json['error']), (413, 'photoTooBig'));

    // Файл крошечный, а обещает 60000 на 60000 точек.
    final bomb = encodePng(twoColors(8, 8));
    final data = ByteData.sublistView(bomb)
      ..setUint32(16, 60000)
      ..setUint32(20, 60000);
    data.setUint32(29, _crc(Uint8List.sublistView(bomb, 12, 29)));
    final (bombStatus, _) = await upload(client, bomb);
    expect(bombStatus, anyOf(413, 415));
  });

  test('места съёмки и описания в файле не остаётся', () async {
    final image = twoColors(300, 200);
    image.exif.imageIfd['Model'] = IfdValueAscii('SecretPhone');
    image.exif.gpsIfd.setGpsLocation(latitude: 41.2995, longitude: 69.2401);
    final bytes = encodeJpg(image);
    expect(has(bytes, 'SecretPhone'), isTrue);
    expect(has(bytes, 'Exif'), isTrue);

    for (final kind in ['avatar', 'photo']) {
      final name = await uploaded(client, bytes: bytes, kind: kind);
      for (final size in ['s', 'l']) {
        final saved = File('${folder.path}/$name-$size.jpg').readAsBytesSync();
        expect(has(saved, 'SecretPhone'), isFalse);
        expect(has(saved, 'Exif'), isFalse);
      }
    }

    // То же с текстом внутри PNG.
    final png = twoColors(20, 20)..textData = {'Comment': 'SecretPlace'};
    final name = await uploaded(client, bytes: encodePng(png));
    final saved = File('${folder.path}/$name-l.jpg').readAsBytesSync();
    expect(has(saved, 'SecretPlace'), isFalse);
  });

  test('аватар квадратный, фото целиком, лишние точки убраны', () async {
    final wide = encodeJpg(twoColors(2400, 1200));
    final avatar = await uploaded(client, bytes: wide);
    for (final (size, side) in [('s', 192), ('l', 512)]) {
      final image = await opened(avatar, size);
      expect((image.width, image.height), (side, side));
      expect(isRed(image.getPixel(5, side ~/ 2)), isTrue);
      expect(isBlue(image.getPixel(side - 5, side ~/ 2)), isTrue);
    }
    final photo = await uploaded(client, bytes: wide, kind: 'photo');
    final large = await opened(photo);
    final small = await opened(photo, 's');
    expect((large.width, large.height), (1600, 800));
    expect((small.width, small.height), (480, 240));

    // Маленькое не растягиваем.
    final tiny = await opened(await uploaded(client));
    expect((tiny.width, tiny.height), (64, 64));
  });

  test('фото, снятое боком, встаёт прямо', () async {
    final image = twoColors(200, 100);
    image.exif.imageIfd.orientation = 6;
    final name = await uploaded(client, bytes: encodeJpg(image), kind: 'photo');
    final saved = await opened(name);
    expect((saved.width, saved.height), (100, 200));
    // Повернули вправо: левый край стал верхом.
    expect(isRed(saved.getPixel(50, 10)), isTrue);
    expect(isBlue(saved.getPixel(50, 190)), isTrue);
  });

  test('PNG и WebP тоже, прозрачное становится белым', () async {
    final clear = Image(width: 40, height: 40, numChannels: 4);
    final palette = twoColors(40, 40).convert(withPalette: true);
    final gray = Image(width: 40, height: 40, numChannels: 1)
      ..clear(ColorUint8(1)..r = 120);
    final deep = twoColors(40, 40).convert(format: Format.uint16);
    for (final bytes in [encodePng(clear), encodeWebP(clear)]) {
      final pixel = (await opened(await uploaded(client, bytes: bytes)))
          .getPixel(20, 20);
      expect([pixel.r, pixel.g, pixel.b], everyElement(greaterThan(250)));
    }
    for (final image in [palette, deep]) {
      final saved = await opened(
        await uploaded(client, bytes: encodePng(image)),
      );
      expect(isRed(saved.getPixel(5, 20)), isTrue);
      expect(isBlue(saved.getPixel(35, 20)), isTrue);
    }
    for (final bytes in [encodePng(gray), encodeJpg(gray)]) {
      final pixel = (await opened(await uploaded(client, bytes: bytes)))
          .getPixel(20, 20);
      expect([pixel.r, pixel.g, pixel.b], everyElement(closeTo(120, 6)));
    }
  });

  test('картинка открывается с правильными заголовками', () async {
    final name = await uploaded(client);
    final response = await open(
      '/files/$name/s',
      origin: 'http://localhost:8771',
    );
    expect(response.headers['content-type'], 'image/jpeg');
    expect(response.headers['cache-control'], contains('immutable'));
    expect(response.headers['x-content-type-options'], 'nosniff');
    expect(response.headers['vary'], 'origin');
    expect(
      response.headers['access-control-allow-origin'],
      'http://localhost:8771',
    );
    // Телефон origin не шлёт, но кеш общий.
    final plain = await open('/files/$name/s');
    expect(plain.headers['vary'], 'origin');
  });

  test('по адресу чужой файл не открыть', () async {
    File('${folder.path}/secret-s.jpg').writeAsStringSync('секрет');
    for (final path in [
      '/files/secret/s',
      '/files/..%2F..%2Fpubspec/s',
      '/files/%2e%2e/%2e%2e/.env',
      '/files/${'a' * 32}/s',
      '/files/${'a' * 32}/x',
      '/files',
      '/files/',
    ]) {
      expect((await open(path)).statusCode, 404, reason: path);
    }
    File('${folder.path}/secret-s.jpg').deleteSync();
  });

  test('слишком частые загрузки отклоняем, через час снова можно', () async {
    await db.rows(
      "UPDATE settings SET value = 3 WHERE key = 'uploads_per_hour'",
    );
    final jpg = encodeJpg(twoColors(16, 16));
    // Сразу пять: пройти должны ровно три. Удалённые тоже в счёт.
    final answers = await Future.wait([
      for (var i = 0; i < 5; i++) upload(stranger, jpg),
    ]);
    expect(answers.where((answer) => answer.$1 == 200), hasLength(3));
    final refused = answers.firstWhere((answer) => answer.$1 == 429).$2;
    expect(refused['error'], 'tooManyPhotos');
    expect(refused['wait'], inInclusiveRange(1, 3600));
    // Другому это не мешает.
    await uploaded(client);
    now = now.add(const Duration(minutes: 61));
    await uploaded(stranger);
    await db.rows(
      "UPDATE settings SET value = 30 WHERE key = 'uploads_per_hour'",
    );
  });

  test('несохранённое удаляется через сутки, нужное остаётся', () async {
    final kept = await uploaded(master);
    await master.ok('PUT', '/me/avatar', {'file': kept});
    final lost = await uploaded(master);
    now = now.add(const Duration(hours: 23));
    await files.clean();
    await opened(lost);
    now = now.add(const Duration(hours: 2));
    await files.clean();
    expect((await open('/files/$lost/s')).statusCode, 404);
    await opened(kept);
    expect(await master.fail('PUT', '/me/avatar', {'file': lost}), 'notFound');
  });

  test('аватар виден там, где человека показывают, и больше нигде', () async {
    final photo = await uploaded(client);
    await client.ok('PUT', '/me/avatar', {'file': photo});
    await master.ok('PUT', '/me/avatar', {'preset': 'wrench'});
    final clientId = (await client.ok('GET', '/me'))['id'] as int;
    final masterId = (await master.ok('GET', '/me'))['id'] as int;

    final page = await client.ok('GET', '/masters/$masterId');
    expect(page['avatar'], 'preset/wrench');

    final booking = await addBooking(db, client: clientId, master: masterId);
    for (final who in [client, master]) {
      final json = await who.ok('GET', '/bookings/$booking');
      expect(json['clientAvatar'], photo);
      expect(json['masterAvatar'], 'preset/wrench');
    }

    await client.ok('POST', '/chats/master/$masterId/messages', {
      'text': 'Здравствуйте',
      'key': 'k1',
    });
    for (final who in [client, master]) {
      final chat = ((await who.ok('GET', '/chats'))['items'] as List).single;
      expect(chat['clientAvatar'], photo);
      expect(chat['masterAvatar'], 'preset/wrench');
    }

    // Постороннему фото клиента не встречается ни в одном ответе.
    final answers = [
      await stranger.ok('GET', '/me'),
      await stranger.ok('GET', '/chats'),
      await stranger.ok('GET', '/masters/$masterId'),
      await stranger.ok('GET', '/masters/$masterId/reviews'),
    ];
    expect(jsonEncode(answers), isNot(contains(photo)));
    final catalog = await open('/masters');
    expect(await catalog.readAsString(), isNot(contains(photo)));

    // Отзыв клиент оставил сам: он для всех.
    await db.rows("UPDATE bookings SET status = 'done' WHERE id = @id", {
      'id': booking,
    });
    await db.rows(
      'INSERT INTO reviews (booking_id, stars, text, tags, photos, created_at) '
      "VALUES (@id, 5, 'Хорошо', '{}', '{}', now())",
      {'id': booking},
    );
    final reviews = await stranger.ok('GET', '/masters/$masterId/reviews');
    expect((reviews['items'] as List).single['authorAvatar'], photo);
  });
}
