import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/photos.dart';
import '../l10n/translations.dart';
import '../screens/photo/camera_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Откуда взять фото.
enum PhotoFrom { shoot, pick }

/// Предлагает снять или выбрать фото с устройства. Возвращает сам файл,
/// null: передумали или не получилось, тогда причину уже показали.
Future<Uint8List?> chooseDevicePhoto(BuildContext context) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final from = await showAppSheet<PhotoFrom>(
    context,
    title: context.t('common.photo'),
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: photoFromButtons(context),
    ),
  );
  if (from == null || !context.mounted) return null;
  return takeDevicePhoto(context, from, isSelfie: false);
}

/// Кнопки панели: закрывают её и отдают [PhotoFrom].
List<Widget> photoFromButtons(BuildContext context) => [
  for (final (from, icon, label) in const [
    (PhotoFrom.shoot, AppIcons.camera, 'photo.shoot'),
    (PhotoFrom.pick, AppIcons.picture, 'photo.pick'),
  ])
    AppButton(
      kind: AppButtonKind.secondary,
      icon: icon,
      label: context.t(label),
      onPressed: () => Navigator.of(context).pop(from),
    ),
];

/// Берёт фото и сам объясняет, если не вышло. На телефоне системная камера,
/// на компьютере наша. [isSelfie]: снимаем себя.
Future<Uint8List?> takeDevicePhoto(
  BuildContext context,
  PhotoFrom from, {
  bool isSelfie = true,
}) async {
  try {
    return await switch (from) {
      PhotoFrom.pick => photoSource.pick(),
      PhotoFrom.shoot when photoSource.usesOwnCamera => openScreen<Uint8List>(
        context,
        const CameraScreen(),
      ),
      PhotoFrom.shoot => photoSource.shoot(isSelfie: isSelfie),
    };
  } on PhotoException catch (error) {
    if (context.mounted) explainPhotoProblem(context, error.problem);
    return null;
  }
}

/// Говорит, почему фото не получилось и что сделать.
void explainPhotoProblem(BuildContext context, PhotoProblem problem) {
  final t = context.t;
  showAppMessage(
    context,
    '${t('photo.${problem.name}')}. ${t('photo.${problem.name}Hint')}',
  );
}

/// Выбранное фото для плитки. С камеры оно огромное, целиком в памяти
/// держать незачем.
ImageProvider smallPhoto(Uint8List bytes) =>
    ResizeImage(MemoryImage(bytes), width: 600, policy: ResizeImagePolicy.fit);
