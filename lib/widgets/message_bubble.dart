import 'package:flutter/material.dart';

import '../data/api.dart';
import '../l10n/call_labels.dart';
import '../l10n/error_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/chat.dart';
import '../screens/photo/photo_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Сообщение в переписке: своё справа, собеседника слева. Сотрудник поддержки
/// подписан именем. Заметка для своих медовая и подписана: с ответом человеку
/// её не спутать.
/// Если не ушло, под ним причина и что можно сделать.
class MessageBubble extends StatelessWidget {
  const MessageBubble(
    this.message, {
    super.key,
    this.error,
    this.photoOf,
    required this.onRetry,
    required this.onDiscard,
  });

  final Message message;

  /// Почему не ушло.
  final ApiException? error;

  /// Загруженное фото сообщения. null: в нём рисунок из приложения.
  final ImageProvider Function(Message message, {bool isLarge})? photoOf;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final hasPhoto = message.photo != null || message.bytes != null;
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
              if ([
                    ?message.author,
                    if (message.isInternal) t('staff.ticket.noteLabel'),
                  ]
                  case final labels when labels.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                  child: Text(labels.join(' · '), style: context.text.small),
                ),
              if (message.call != null)
                _call(context, note)
              else if (!hasPhoto)
                _text(context, note)
              else
                SizedBox(width: 200, child: _photo(context, note)),
              if (message.state == MessageState.failed) ..._failed(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photo(BuildContext context, String note) {
    final label = '${context.t('common.photo')}, $note';
    final photoOf = this.photoOf;
    if (photoOf == null) {
      return Semantics(
        image: true,
        label: label,
        child: AppImage(message.photo!, height: 150, radius: AppRadius.card),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: AppSpacing.xxs,
      children: [
        AppPhoto(
          photoOf(message),
          label: label,
          height: 150,
          radius: AppRadius.card,
          onTap: () =>
              openScreen(context, PhotoScreen(photoOf(message, isLarge: true))),
        ),
        // Загрузка на мобильном интернете долгая: видно, что она идёт.
        if (message.state != MessageState.failed)
          ExcludeSemantics(child: Text(note, style: context.text.small)),
      ],
    );
  }

  /// Причина, «Удалить» и «Повторить».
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
    final colors = context.colors;
    final (background, ink, soft) = message.isInternal
        ? (colors.accent, colors.onAccent, colors.onAccent)
        : message.fromMe
        ? (colors.brand, colors.onBrand, colors.onBrandSoft)
        : (colors.surface, null, null);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.card,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.text, style: context.text.input.copyWith(color: ink)),
            // Не ушло: времени нет, причина ниже.
            if (message.state != MessageState.failed)
              Text(note, style: context.text.small.copyWith(color: soft)),
          ],
        ),
      ),
    );
  }
}
