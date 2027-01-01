import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../data/session.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../models/work.dart';
import '../screens/order/order_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Открывает форму заявки. Мастер на паузе: кнопка неактивна, над ней
/// объяснение.
class RequestButton extends StatefulWidget {
  const RequestButton({
    super.key,
    required this.master,
    required this.label,
    this.work,
    this.kind = AppButtonKind.primary,
  });

  final Master master;
  final String label;

  /// Работа, с которой нажали «Хочу так же».
  final Work? work;
  final AppButtonKind kind;

  @override
  State<RequestButton> createState() => _RequestButtonState();
}

class _RequestButtonState extends State<RequestButton> {
  @override
  void initState() {
    super.initState();
    // Каталог загрузили давно, и пауза могла закончиться.
    if (currentMaster(widget.master).isPaused) {
      Future.microtask(() => catalog.refresh(widget.master.id));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: catalog,
    builder: (context, _) {
      final master = currentMaster(widget.master);
      final isOwn = session.isOwn(master);
      final isPaused = master.isPaused && !isOwn;
      final button = AppButton(
        label: widget.label,
        kind: widget.kind,
        onPressed: isOwn || isPaused
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      OrderScreen(master: master, work: widget.work),
                ),
              ),
      );
      if (!isPaused) return button;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Text(
            context.t('master.pausedHint'),
            textAlign: TextAlign.center,
            style: context.text.caption,
          ),
          button,
        ],
      );
    },
  );
}
