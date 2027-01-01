import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Одно фото крупно, его можно приблизить. Макета нет.
class PhotoScreen extends StatelessWidget {
  const PhotoScreen(this.image, {super.key});

  final ImageProvider image;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: AppSystemBars.of(context),
    child: Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            maxScale: 6,
            child: SafeArea(
              child: Image(
                image: image,
                semanticLabel: context.t('common.photo'),
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : Center(
                        child: AppLoading(label: context.t('common.loading')),
                      ),
                errorBuilder: (_, _, _) => Center(
                  child: AppEmpty(
                    icon: AppIcons.picture,
                    title: context.t('photo.notLoaded'),
                    hint: context.t('error.retryHint'),
                  ),
                ),
              ),
            ),
          ),
          const SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.page),
                child: AppBackButton(),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
