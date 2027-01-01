import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/photos.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Открывает файл как картинку. Огромную сразу уменьшает: памяти телефона
/// на неё не хватит. Поворот из EXIF учтён.
Future<ui.Image> decodePhoto(Uint8List bytes) async {
  const maxSide = 2048;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final side = max(width, height);
        if (side <= maxSide) return const ui.TargetImageSize();
        return width > height
            ? const ui.TargetImageSize(width: maxSide)
            : const ui.TargetImageSize(height: maxSide);
      },
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  } catch (_) {
    throw const PhotoException(PhotoProblem.wrongType);
  }
}

/// Квадрат из фото новым файлом. В нём только сама картинка: место съёмки
/// и модель телефона с устройства не уходят.
Future<Uint8List> cropPhoto(ui.Image photo, AppCrop crop) async {
  final rect = crop.rect(Size(photo.width.toDouble(), photo.height.toDouble()));
  final side = min(768, rect.width.round());
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    photo,
    rect,
    Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
    Paint()..filterQuality = FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(side, side);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// Выбрать квадрат из фото и сохранить. Не сохранилось: экран остаётся,
/// и выбирать заново не нужно.
class CropScreen extends StatefulWidget {
  const CropScreen({super.key, required this.photo, required this.onSave});

  final ui.Image photo;

  /// Отказ это [ApiException].
  final Future<void> Function(Uint8List bytes) onSave;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late final _size = Size(
    widget.photo.width.toDouble(),
    widget.photo.height.toDouble(),
  );
  late var _crop = AppCrop.middle(_size);
  bool _saving = false;
  String? _error;

  /// Положений ползунка: по десятой доле.
  static const _steps = (AppCrop.maxZoom - 1) * 10;

  @override
  void dispose() {
    widget.photo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(await cropPhoto(widget.photo, _crop));
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = context.t.error(error);
      });
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final error = _error;
    return AppPage(
      title: t('photo.crop'),
      gap: AppSpacing.xl,
      bottom: AppButton(
        label: t('common.save'),
        loading: _saving,
        onPressed: _save,
      ),
      children: [
        Text(t('photo.cropHint'), style: context.text.lead),
        // На телефоне боком и на низком окне ползунок тоже виден.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: max(200, MediaQuery.sizeOf(context).height * 0.5),
          ),
          child: IgnorePointer(
            ignoring: _saving,
            child: AppPhotoCrop(
              photo: widget.photo,
              crop: _crop,
              label: t('avatar.title'),
              onChanged: (crop) => setState(() => _crop = crop),
            ),
          ),
        ),
        AppSliderRow(
          label: t('photo.zoom'),
          value: ((_crop.zoom - 1) * 10).round(),
          max: _steps.round(),
          text: (value) => '${100 + value * 10}%',
          onChanged: (value) => setState(
            () => _crop = AppCrop(
              center: _crop.center,
              zoom: 1 + value / 10,
            ).inside(_size),
          ),
        ),
        if (error != null) AppErrorText(error),
      ],
    );
  }
}
