import 'package:flutter/material.dart';

import '../foundation/app_theme.dart';

/// Прокрутка страницы с фото вверху. Фото заходит под часы и значки телефона,
/// а когда оно уехало, под ними появляется полоска, чтобы текст не наезжал.
class AppCoverScroll extends StatefulWidget {
  const AppCoverScroll({
    super.key,
    required this.coverHeight,
    required this.child,
  });

  /// Высота фото вверху страницы.
  final double coverHeight;
  final Widget child;

  @override
  State<AppCoverScroll> createState() => _AppCoverScrollState();
}

class _AppCoverScrollState extends State<AppCoverScroll> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusBar = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        SingleChildScrollView(controller: _controller, child: widget.child),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: statusBar,
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final coverGone =
                  _controller.hasClients &&
                  _controller.offset > widget.coverHeight - statusBar;
              return coverGone
                  ? ColoredBox(color: context.colors.surface)
                  : const SizedBox.shrink();
            },
          ),
        ),
      ],
    );
  }
}
