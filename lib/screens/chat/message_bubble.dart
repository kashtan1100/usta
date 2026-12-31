import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../ui_kit/ui_kit.dart';

/// Сообщение в переписке: своё справа, мастера слева, звонок по центру.
class MessageBubble extends StatelessWidget {
  const MessageBubble(this.message, {super.key});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final time = t.time(message.time);
    final side = message.fromMe ? Alignment.centerRight : Alignment.centerLeft;

    return switch (message) {
      TextMessage(:final text) => _aside(side, _text(context, text, time)),
      PhotoMessage(:final photo) => Align(
        alignment: side,
        child: Semantics(
          image: true,
          label: '${t('common.photo')}, $time',
          child: SizedBox(
            width: 200,
            child: AppImage(photo, height: 150, radius: AppRadius.card),
          ),
        ),
      ),
      CallMessage(:final duration) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: AppSpacing.xs,
        children: [
          AppIcon(
            AppIcons.phone,
            size: 16,
            color: context.colors.textSecondary,
          ),
          Flexible(
            child: Text(
              '${t('chat.callLog', {'duration': t.callDuration(duration)})}'
              ', $time',
              style: context.text.small,
            ),
          ),
        ],
      ),
    };
  }

  /// Не на всю ширину, как в макете: 280 из 358.
  Widget _aside(Alignment side, Widget child) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: side,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: constraints.maxWidth * 280 / 358),
        child: child,
      ),
    ),
  );

  Widget _text(BuildContext context, String text, String time) {
    final fromMe = message.fromMe;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: fromMe ? context.colors.brand : context.colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: fromMe
                  ? context.text.input.copyWith(color: context.colors.onBrand)
                  : context.text.input,
            ),
            Text(
              time,
              style: fromMe
                  ? context.text.small.copyWith(
                      color: context.colors.onBrandSoft,
                    )
                  : context.text.small,
            ),
          ],
        ),
      ),
    );
  }
}
