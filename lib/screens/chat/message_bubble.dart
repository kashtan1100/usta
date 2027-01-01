import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../l10n/call_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../ui_kit/ui_kit.dart';

/// Сообщение в переписке: своё справа, собеседника слева.
/// Если не ушло, под ним причина и что можно сделать.
class MessageBubble extends StatelessWidget {
  const MessageBubble(
    this.message, {
    super.key,
    this.error,
    required this.onRetry,
    required this.onDiscard,
  });

  final Message message;

  /// Почему не ушло.
  final ApiException? error;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final photo = message.photo;
    final note = switch (message.state) {
      MessageState.sent => t.time(message.time),
      MessageState.sending => t('chat.sending'),
      MessageState.failed => t('chat.failed'),
    };
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: message.fromMe
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: ConstrainedBox(
          // Не на всю ширину, как в макете: 280 из 358.
          constraints: BoxConstraints(
            maxWidth: constraints.maxWidth * 280 / 358,
          ),
          child: Column(
            crossAxisAlignment: message.fromMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (message.call != null)
                _call(context, note)
              else if (photo == null)
                _text(context, note)
              else
                Semantics(
                  image: true,
                  label: '${t('common.photo')}, $note',
                  child: SizedBox(
                    width: 200,
                    child: AppImage(photo, height: 150, radius: AppRadius.card),
                  ),
                ),
              if (message.state == MessageState.failed) ..._failed(context),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _failed(BuildContext context) {
    final t = context.t;
    final error = this.error;
    return [
      const SizedBox(height: AppSpacing.xxs),
      AppErrorText(
        [t('chat.failed'), if (error != null) t.error(error)].join('. '),
        textAlign: TextAlign.end,
      ),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: AppSpacing.page,
        children: [
          AppLinkButton(label: t('chat.discard'), onTap: onDiscard),
          AppLinkButton(label: t('common.retry'), onTap: onRetry),
        ],
      ),
    ];
  }

  /// Звонок. Пропущенный красным: на него стоит ответить.
  Widget _call(BuildContext context, String note) {
    final t = context.t;
    final isMissed = t.isMissed(message);
    final color = isMissed ? context.colors.danger : context.colors.ink;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.card,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.md,
          children: [
            AppIcon(AppIcons.phone, size: 22, color: color),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.callRecord(message),
                    style: context.text.input.copyWith(color: color),
                  ),
                  Text(note, style: context.text.small),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _text(BuildContext context, String note) {
    final fromMe = message.fromMe;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.card,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: fromMe ? context.colors.brand : context.colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.text,
              style: fromMe
                  ? context.text.input.copyWith(color: context.colors.onBrand)
                  : context.text.input,
            ),
            // Не ушло: времени нет, причина ниже.
            if (message.state != MessageState.failed)
              Text(
                note,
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
