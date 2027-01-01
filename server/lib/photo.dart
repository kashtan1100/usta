import 'dart:typed_data';

import 'package:image/image.dart';

import 'http.dart';

/// Больше точек в фото не принимаем: сервер разворачивает его в памяти.
const maxPhotoPixels = 50 * 1000 * 1000;

/// Виды фото и до скольких точек их уменьшать: `s` для списков, `l` крупно.
enum PhotoKind {
  /// Квадрат из середины. Самый крупный аватар 136 на экране звонка.
  avatar(small: 192, large: 512),

  /// Фото целиком, размер по длинной стороне.
  photo(small: 480, large: 1600),

  /// То же для поддержки: чеки и документы открываются только со входом.
  support(small: 480, large: 1600, isPrivate: true);

  const PhotoKind({
    required this.small,
    required this.large,
    this.isPrivate = false,
  });

  final int small;
  final int large;

  /// Лежит отдельно, `/files/<имя>` его не отдаёт.
  final bool isPrivate;
}

/// Проверяет, что это правда фото, и пересобирает его заново в двух размерах.
///
/// Тип смотрим по содержимому, имени и заголовкам не верим. В новый файл
/// попадают только точки картинки: место съёмки, модель телефона и всё, что
/// спрятали внутри, остаются в старом. Работает долго, звать в `Isolate.run`.
Map<String, Uint8List> preparePhoto(Uint8List bytes, PhotoKind kind) {
  const wrong = ApiError(415, 'notPhoto');
  final Image image;
  try {
    image = _decode(bytes, kind) ?? (throw wrong);
  } on ImageException {
    throw wrong;
  }
  return {
    's': _encode(image, kind, kind.small),
    'l': _encode(image, kind, kind.large),
  };
}

/// Открывает JPEG, PNG или WebP. null: это не фото или оно слишком большое.
Image? _decode(Uint8List bytes, PhotoKind kind) {
  final Decoder decoder;
  if (JpegDecoder().isValidFile(bytes)) {
    decoder = JpegDecoder(maxPixels: maxPhotoPixels);
  } else if (PngDecoder().isValidFile(bytes)) {
    decoder = PngDecoder(maxPixels: maxPhotoPixels);
  } else if (WebPDecoder().isValidFile(bytes)) {
    decoder = WebPDecoder()..maxPixels = maxPhotoPixels;
  } else {
    return null;
  }
  // Сначала только размеры из начала файла: крошечный файл может обещать
  // картинку на гигабайты.
  final info = decoder.startDecode(bytes);
  if (info == null || info.width < 1 || info.height < 1) return null;
  if (info.width * info.height > maxPhotoPixels) {
    throw const ApiError(413, 'photoTooBig');
  }
  if (decoder is! JpegDecoder) return decoder.decode(bytes, frame: 0);
  // JPEG умеет сразу раскрываться уменьшенным: быстрее и меньше памяти.
  final side = kind == PhotoKind.avatar
      ? (info.width < info.height ? info.width : info.height)
      : (info.width > info.height ? info.width : info.height);
  final scale = [8, 4, 2].where((scale) => side ~/ scale >= kind.large);
  return JpegDecoder(
    maxPixels: maxPhotoPixels,
    scale: scale.firstOrNull ?? 1,
  ).decode(bytes);
}

/// Поворачивает как надо, уменьшает и сохраняет заново в JPEG.
Uint8List _encode(Image source, PhotoKind kind, int size) {
  // Телефон кладёт фото на бок и пишет в EXIF, как его повернуть.
  var image = bakeOrientation(source);
  // Палитра, серое и 16 бит: дальше везде обычный цвет.
  if (image.hasPalette ||
      image.numChannels < 3 ||
      image.format != Format.uint8) {
    image = image.convert(format: Format.uint8, numChannels: 4);
  }
  if (kind == PhotoKind.avatar) {
    final side = image.width < image.height ? image.width : image.height;
    image = copyCrop(
      image,
      x: (image.width - side) ~/ 2,
      y: (image.height - side) ~/ 2,
      width: side,
      height: side,
    );
  }
  final isWide = image.width >= image.height;
  if ((isWide ? image.width : image.height) > size) {
    image = copyResize(
      image,
      width: isWide ? size : null,
      height: isWide ? null : size,
      interpolation: Interpolation.average,
    );
  }
  // Новый лист: прозрачное становится белым, а описания файла не переходят.
  final clean = Image(width: image.width, height: image.height);
  clean.clear(ColorRgb8(255, 255, 255));
  compositeImage(clean, image);
  return encodeJpg(clean, quality: 86);
}
