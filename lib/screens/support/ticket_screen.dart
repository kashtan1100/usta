import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/photos.dart';
import '../../data/session.dart';
import '../../data/support.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/support_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../models/support.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/conversation_view.dart';
import '../../widgets/device_photo.dart';
import 'support_screen.dart';

/// Одно обращение: переписка с поддержкой. Макета нет, вид как у чата.
class TicketScreen extends StatefulWidget {
  const TicketScreen(this.ticket, {super.key});

  final Ticket ticket;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  bool _closing = false;

  Future<void> _close() async {
    if (_closing) return;
    setState(() => _closing = true);
    try {
      await support.close(widget.ticket);
    } on ApiException catch (error) {
      if (mounted) showAppMessage(context, context.t.error(error));
    }
    if (mounted) setState(() => _closing = false);
  }

  Future<bool> _sendPhoto(Ticket ticket) async {
    final bytes = await chooseDevicePhoto(context);
    if (bytes == null) return false;
    support.sendPhoto(ticket, bytes);
    return true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => session.isSignedIn
        ? AnnotatedRegion(
            value: AppSystemBars.of(context),
            child: Scaffold(
              body: ConversationView<Ticket>(
                store: support,
                find: () => widget.ticket,
                maxLength: 4000,
                header: _header,
                about: _about,
                empty: () => const SizedBox.shrink(),
                note: _note,
                photoOf: _photoOf,
                onSend: (ticket) async {
                  support.sendDraft(ticket);
                  return true;
                },
                onPhoto: _sendPhoto,
              ),
            ),
          )
        // Вход устарел: переписку прячем.
        : AppPage(
            title: context.t('support.title'),
            children: const [SupportGuest()],
          ),
  );

  Widget _header(Ticket ticket) {
    final t = context.t;
    return ConversationHeader(
      leading: const AppBackButton(),
      picture: const AppIcon(AppIcons.support, size: 28),
      title: t('support.title'),
      // Кто отвечает, а пока никто не взял, чей ход.
      subtitle: [?ticket.info.agent, t.ticketState(ticket.info)].join('. '),
    );
  }

  /// О чём обращение. Пока ждём поддержку, здесь же «Вопрос решён».
  Widget _about(Ticket ticket) {
    final t = context.t;
    final info = ticket.info;
    final booking = info.booking;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t(info.topic.labelKey), style: context.text.name),
              if (booking != null)
                Text(
                  t.bookingLine(booking.task, booking.startsAt),
                  style: context.text.caption,
                ),
            ],
          ),
          if (info.state == TicketState.support)
            AppButton(
              label: t('support.solved'),
              kind: AppButtonKind.secondary,
              loading: _closing,
              onPressed: _close,
            ),
        ],
      ),
    );
  }

  /// Поддержка ответила: «Вопрос решён» рядом с полем, далеко не искать.
  Widget? _note(Ticket ticket) => switch (ticket.info.state) {
    TicketState.support => null,
    TicketState.user => Align(
      alignment: Alignment.centerLeft,
      child: AppLinkButton(
        label: context.t('support.solved'),
        onTap: _closing ? null : _close,
      ),
    ),
    TicketState.closed => Text(
      context.t('support.closedNote'),
      style: context.text.caption,
    ),
  };

  static ImageProvider _photoOf(Message message, {bool isLarge = false}) {
    // Только что выбранное показываем сразу, не дожидаясь сервера.
    if (message.bytes case final Uint8List bytes) {
      return isLarge ? MemoryImage(bytes) : smallPhoto(bytes);
    }
    return supportImage(message.photo!, isLarge: isLarge);
  }
}
