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
        RemovePhotoButton(onTap: () => onChanged(null)),
      ],
    );
  }
}

/// Сколько угодно фото и плитка «Фото» в конце.
class PhotoTiles extends StatelessWidget {
  const PhotoTiles({super.key, required this.photos, required this.onChanged});

  final List<String> photos;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) => PhotoGrid(
    children: [
      for (final (index, photo) in photos.indexed)
        PhotoTile(
          photo: photo,
          height: PhotoGrid.height,
          onChanged: (picked) => onChanged([
            ...photos.take(index),
            ?picked,
            ...photos.skip(index + 1),
          ]),
        ),
      PhotoTile(
        photo: null,
        height: PhotoGrid.height,
        onChanged: (picked) => onChanged([...photos, ?picked]),
      ),
    ],
  );
}

/// Плитки фото в форме: по три в ряд на телефоне, больше на широком экране.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({super.key, required this.children});

  final List<Widget> children;

  /// Высота плитки, как в макете.
  static const height = 108.0;

  @override
  Widget build(BuildContext context) => AppGrid(
    minItemWidth: 110,
    minColumns: 3,
    gap: AppSpacing.sm,
    rowGap: AppSpacing.sm,
    children: children,
  );
}

/// Крестик в углу фото. Класть в `Stack` поверх него.
class RemovePhotoButton extends StatelessWidget {
  const RemovePhotoButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Positioned(
    right: AppSpacing.sm,
    top: AppSpacing.sm,
    child: AppIconButton(
      icon: AppIcons.close,
      label: context.t('newWork.removePhoto'),
      onPressed: onTap,
    ),
  );
}
