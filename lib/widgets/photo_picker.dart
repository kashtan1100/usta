import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// ТЕСТОВАЯ ЗАГЛУШКА вместо камеры и галереи: предлагает выбрать рисунок
/// из `assets/images`. Возвращает его имя для [AppImage], null если передумали.
///
/// Настоящий выбор фото и загрузку на сервер подключать здесь: экраны вызывают
/// только [pickPhoto]. Показ загруженных фото меняется в [AppImage].
// TODO: заменить на настоящий выбор фото, когда появится сервер.
Future<String?> pickPhoto(BuildContext context) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.background,
  constraints: const BoxConstraints(maxWidth: AppWidth.form),
  builder: (_) => const _TestPhotos(),
);

const _testPhotos = [
  'before',
  'bathroom',
  'shower',
  'sink',
  'faucet',
  'boiler',
  'panel',
  'lamps',
  'sockets',
];

class _TestPhotos extends StatelessWidget {
  const _TestPhotos();

  @override
  Widget build(BuildContext context) {
    final title = context.t('common.photo');
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: AppContent(
        child: AppSection(
          title: title,
          child: AppGrid(
            minItemWidth: 90,
            minColumns: 3,
            gap: AppSpacing.sm,
            rowGap: AppSpacing.sm,
            children: [
              for (final (index, photo) in _testPhotos.indexed)
                AppImageButton(
                  photo,
                  label: '$title ${index + 1}',
                  height: 112,
                  onTap: () => Navigator.of(context).pop(photo),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
