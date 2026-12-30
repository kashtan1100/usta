import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/photo_picker.dart';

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

  Future<void> _pick(
    BuildContext context,
    ValueChanged<String> onPicked,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final photo = await pickPhoto(context);
    if (photo != null && context.mounted) onPicked(photo);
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
            _tile(context, t('common.before'), before, onBefore),
            _tile(context, t('common.after'), after, onAfter, accent: true),
            for (final (index, photo) in more.indexed)
              _tile(
                context,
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
        if (errorText != null)
          Text(
            errorText,
            style: AppText.small.copyWith(color: AppColors.danger),
          ),
        AppButton(
          label: t('newWork.addPhoto'),
          kind: AppButtonKind.secondary,
          icon: AppIcons.plus,
          onPressed: () => _pick(context, (photo) => onMore([...more, photo])),
        ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    String? label,
    String? photo,
    ValueChanged<String?> onChanged, {
    bool accent = false,
  }) {
    final t = context.t;
    void pick() => _pick(context, onChanged);

    return LayoutBuilder(
      builder: (context, constraints) {
        // 172 как в макете, на широком экране выше.
        final height = constraints.maxWidth.clamp(140.0, 240.0);
        if (photo == null) {
          return AppPhotoButton(
            label: label ?? t('common.photo'),
            height: height,
            onTap: pick,
          );
        }
        return Stack(
          children: [
            AppImageButton(
              photo,
              label: label ?? t('common.photo'),
              height: height,
              onTap: pick,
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
      },
    );
  }
}
