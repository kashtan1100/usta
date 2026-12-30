import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/photo_picker.dart';
import '../../widgets/photo_tiles.dart';

/// Фото новой работы: «До», «После» и сколько угодно ещё.
/// Нажатие на фото меняет его, крестик убирает.
class PhotosField extends StatelessWidget {
  const PhotosField({
    super.key,
    required this.before,
    required this.after,
    required this.more,
    required this.onBefore,
    required this.onAfter,
    required this.onMore,
    this.errorText,
  });

  final String? before;
  final String? after;
  final List<String> more;
  final ValueChanged<String?> onBefore;
  final ValueChanged<String?> onAfter;
  final ValueChanged<List<String>> onMore;
  final String? errorText;

  Future<void> _addMore(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final photo = await pickPhoto(context);
    if (photo != null && context.mounted) onMore([...more, photo]);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final errorText = this.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        AppGrid(
          minItemWidth: 300,
          minColumns: 2,
          children: [
            _tile(t('common.before'), before, onBefore),
            _tile(t('common.after'), after, onAfter, accent: true),
            for (final (index, photo) in more.indexed)
              _tile(
                null,
                photo,
                (picked) => onMore([
                  ...more.take(index),
                  ?picked,
                  ...more.skip(index + 1),
                ]),
              ),
          ],
        ),
        if (errorText != null) AppErrorText(errorText),
        AppButton(
          label: t('newWork.addPhoto'),
          kind: AppButtonKind.secondary,
          icon: AppIcons.plus,
          onPressed: () => _addMore(context),
        ),
      ],
    );
  }

  Widget _tile(
    String? label,
    String? photo,
    ValueChanged<String?> onChanged, {
    bool accent = false,
  }) => LayoutBuilder(
    builder: (context, constraints) => PhotoTile(
      photo: photo,
      label: label,
      accent: accent,
      // 172 как в макете, на широком экране выше.
      height: constraints.maxWidth.clamp(140.0, 240.0),
      onChanged: onChanged,
    ),
  );
}
