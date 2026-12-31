import 'dart:ui';

import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../foundation/app_layout.dart';
import '../foundation/app_sizes.dart';
import 'app_badges.dart';
import 'app_icon.dart';
import 'app_icon_button.dart';

/// Фото, которые листают: пальцем, мышью, а на большом экране ещё
/// и стрелками. Внизу справа видно, какое сейчас: «2 / 4».
///
/// Какое показать, говорит экран: [index]. Если фото одно, это просто оно.
class AppGallery extends StatefulWidget {
  const AppGallery({
    super.key,
    required this.height,
    required this.index,
    required this.onChanged,
    required this.children,
  });

  final double height;
  final int index;
  final ValueChanged<int> onChanged;

  /// Обычно `AppImage` с radius: 0 и той же высотой.
  final List<Widget> children;

  @override
  State<AppGallery> createState() => _AppGalleryState();
}

class _AppGalleryState extends State<AppGallery> {
  late final _controller = PageController(initialPage: widget.index);
  late int _index = widget.index;

  @override
  void didUpdateWidget(AppGallery old) {
    super.didUpdateWidget(old);
    if (widget.index != old.index && widget.index != _index) _go(widget.index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _onPage(int index) {
    setState(() => _index = index);
    widget.onChanged(index);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final count = widget.children.length;
    if (count == 1) return widget.children.single;

    final hasArrows = !AppLayout.of(context).isPhone;
    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: ScrollConfiguration(
              // Мышью списки обычно не тянут, а фото хочется.
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: PointerDeviceKind.values.toSet(),
                scrollbars: false,
              ),
              child: PageView(
                controller: _controller,
                onPageChanged: _onPage,
                children: widget.children,
              ),
            ),
          ),
          if (hasArrows && _index > 0)
            _arrow(
              Alignment.centerLeft,
              AppIcons.back,
              t('common.prevPhoto'),
              _index - 1,
            ),
          if (hasArrows && _index < count - 1)
            _arrow(
              Alignment.centerRight,
              AppIcons.next,
              t('common.nextPhoto'),
              _index + 1,
            ),
          Positioned(
            right: AppSpacing.lg,
            bottom: AppSpacing.lg,
            child: IgnorePointer(
              child: Semantics(
                label: t('common.photoOf', {
                  'number': _index + 1,
                  'count': count,
                }),
                excludeSemantics: true,
                child: AppPhotoLabel('${_index + 1} / $count'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _arrow(Alignment side, AppIcons icon, String label, int target) =>
      Align(
        alignment: side,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: AppIconButton(
            icon: icon,
            label: label,
            onPressed: () => _go(target),
          ),
        ),
      );
}
