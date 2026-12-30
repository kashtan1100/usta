import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';
import 'photo_picker.dart';

/// Одно фото в форме. Пустая плитка предлагает его добавить, нажатие на фото
/// меняет его, крестик убирает.
class PhotoTile extends StatelessWidget {
  const PhotoTile({
    super.key,
    required this.photo,
    required this.height,
    required this.onChanged,
    this.label,
    this.accent = false,
  });

  final String? photo;
  final double height;

  /// null: фото убрали.
  final ValueChanged<String?> onChanged;

  /// Метка на фото: «До», «После». [accent]: медовая.
  final String? label;
  final bool accent;

  Future<void> _pick(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final photo = await pickPhoto(context);
    if (photo != null && context.mounted) onChanged(photo);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final photo = this.photo;
    final label = this.label;
    if (photo == null) {
      return AppPhotoButton(
        label: label ?? t('common.photo'),
        height: height,
        onTap: () => _pick(context),
      );
    }
    return Stack(
      children: [
        AppImageButton(
          photo,
          label: label ?? t('common.photo'),
          height: height,
          onTap: () => _pick(context),
        ),
        if (label != null)
          Positioned(
            left: AppSpacing.md,
            bottom: AppSpacing.lg,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AppPhotoLabel(label, accent: accent),
              ),
            ),
          ),
        Positioned(
          right: AppSpacing.sm,
          top: AppSpacing.sm,
          child: AppIconButton(
            icon: AppIcons.close,
            label: t('newWork.removePhoto'),
            onPressed: () => onChanged(null),
          ),
        ),
      ],
    );
  }
}

/// Сколько угодно фото и плитка «Фото» в конце.
class PhotoTiles extends StatelessWidget {
  const PhotoTiles({super.key, required this.photos, required this.onChanged});

  final List<String> photos;
  final ValueChanged<List<String>> onChanged;

  /// Как в макете.
  static const _height = 108.0;

  @override
  Widget build(BuildContext context) => AppGrid(
    minItemWidth: 110,
    minColumns: 3,
    gap: AppSpacing.sm,
    rowGap: AppSpacing.sm,
    children: [
      for (final (index, photo) in photos.indexed)
        PhotoTile(
          photo: photo,
          height: _height,
          onChanged: (picked) => onChanged([
            ...photos.take(index),
            ?picked,
            ...photos.skip(index + 1),
          ]),
        ),
      PhotoTile(
        photo: null,
        height: _height,
        onChanged: (picked) => onChanged([...photos, ?picked]),
      ),
    ],
  );
}
