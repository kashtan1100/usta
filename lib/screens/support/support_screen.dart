import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../data/support.dart';
import '../../l10n/chat_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/support_labels.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/live_data.dart';
import '../login/phone_screen.dart';
import 'new_ticket_screen.dart';
import 'ticket_screen.dart';

/// Обращения в поддержку, сначала свежие. Макета нет. Открывается и тому,
/// кому закрыли доступ.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  Future<void> _more(BuildContext context) async {
    try {
      await support.loadMore();
    } on ApiException catch (error) {
      if (context.mounted) showAppMessage(context, context.t.error(error));
    }
  }

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 5),
    load: support.load,
    child: ListenableBuilder(
      listenable: Listenable.merge([support, session]),
      builder: (context, _) {
        final t = context.t;
        return AppPage(
          title: t('support.title'),
          gap: AppSpacing.md,
          bottom: session.isSignedIn
              ? AppButton(
                  label: t('support.write'),
                  onPressed: () => openScreen(context, const NewTicketScreen()),
                )
              : null,
          children: session.isSignedIn
              ? _content(context)
              : const [SupportGuest()],
        );
      },
    ),
  );

  List<Widget> _content(BuildContext context) {
    final t = context.t;
    final list = support.list;
    final error = support.error;
    if (list.isEmpty) {
      if (support.isLoaded) {
        return [
          AppEmpty(
            icon: AppIcons.support,
            title: t('support.empty'),
            hint: t('support.emptyHint'),
          ),
        ];
      }
      return [
        if (error == null)
          AppLoading(label: t('common.loading'))
        else
          AppEmpty(
            icon: AppIcons.offline,
            title: t.error(error),
            hint: t('error.retryHint'),
            action: AppButton(
              label: t('common.retry'),
              onPressed: support.load,
            ),
          ),
      ];
    }
    return [
      // Показываем прежние, но честно говорим, что они не свежие.
      if (error != null) AppErrorText(t.error(error)),
      for (final ticket in list) TicketCard(ticket),
      if (support.hasMore)
        AppButton(
          label: t('common.showMore'),
          kind: AppButtonKind.secondary,
          loading: support.loadingMore,
          onPressed: () => _more(context),
        ),
    ];
  }
}

/// Обращение в списке: тема, последнее сообщение, чей ход и о какой записи.
class TicketCard extends StatelessWidget {
  const TicketCard(this.ticket, {super.key, this.onTap});

  final Ticket ticket;

  /// null: открыть обращение.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final info = ticket.info;
    final last = ticket.last!;
    final booking = info.booking;
    return AppCard(
      onTap: onTap ?? () => openScreen(context, TicketScreen(ticket)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          AppListRow(
            title: t(info.topic.labelKey),
            subtitle: t.messageSummary(last),
            subtitleMaxLines: 1,
            trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: AppSpacing.xxs,
              children: [
                Text(
                  t.shortDate(last.time, now: DateTime.now()),
                  style: context.text.small,
                ),
                if (ticket.unread > 0)
                  Semantics(
                    label: t('chats.unread', {'count': ticket.unread}),
                    excludeSemantics: true,
                    child: AppCountBadge(ticket.unread),
                  ),
              ],
            ),
          ),
          if (booking != null)
            Text(
              t.bookingLine(booking.task, booking.startsAt),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: AppStatusLabel(t.ticketState(info), tone: info.tone),
          ),
        ],
      ),
    );
  }
}

/// Писать в поддержку можно только после входа: иначе некому отвечать.
class SupportGuest extends StatelessWidget {
  const SupportGuest({super.key});

  @override
  Widget build(BuildContext context) => AppEmpty(
    icon: AppIcons.support,
    title: context.t('chats.guest'),
    hint: context.t('support.guestHint'),
    action: AppButton(
      label: context.t('login.submit'),
      onPressed: () => requireSignIn(context),
    ),
  );
}
