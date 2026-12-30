import 'package:flutter/material.dart';

import '../../data/chats.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';
import '../chat/chat_screen.dart';
import '../chat/chat_view.dart';

/// Список переписок. Показывается внутри главной, рядом с её меню.
///
/// На телефоне и планшете чат открывается отдельным экраном,
/// на компьютере справа от списка.
class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key, required this.onFindMaster});

  /// Чатов нет, а человек хочет найти мастера.
  final VoidCallback onFindMaster;

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  /// Открытый справа, только на компьютере.
  Chat? _selected;

  void _open(Chat chat) {
    if (AppLayout.of(context).isDesktop) {
      setState(() => _selected = chat);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ChatScreen(master: chat.master)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: chats,
    builder: (context, _) {
      final list = chats.list;
      final isDesktop = AppLayout.of(context).isDesktop;
      if (list.isEmpty || !isDesktop) return _list(list);

      final selected = _selected;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 380, child: _list(list, selected: selected)),
          Expanded(
            child: selected == null
                ? Center(
                    child: SingleChildScrollView(
                      child: AppEmpty(
                        icon: AppIcons.chat,
                        title: context.t('chats.select'),
                        hint: context.t('chats.selectHint'),
                      ),
                    ),
                  )
                : ChatView(key: ValueKey(selected.master.id), chat: selected),
          ),
        ],
      );
    },
  );

  Widget _list(List<Chat> list, {Chat? selected}) {
    final t = context.t;
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + AppSpacing.page,
        bottom: 24,
      ),
      child: AppContent(
        maxWidth: AppWidth.form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(t('nav.chats'), style: AppText.display),
            ),
            const SizedBox(height: AppSpacing.xl),
            if (list.isEmpty)
              AppEmpty(
                icon: AppIcons.chat,
                title: t('chats.empty'),
                hint: t('chats.emptyHint'),
                action: AppButton(
                  label: t('chats.findMaster'),
                  onPressed: widget.onFindMaster,
                ),
              )
            else
              Column(
                spacing: AppSpacing.md,
                children: [
                  for (final chat in list)
                    _ChatRow(
                      chat: chat,
                      selected: chat == selected,
                      onTap: () => _open(chat),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({
    required this.chat,
    required this.selected,
    required this.onTap,
  });

  final Chat chat;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final last = chat.messages.last;
    return AppCard(
      onTap: onTap,
      selected: selected,
      child: AppListRow(
        leading: MasterAvatar(chat.master),
        title: chat.master.name,
        subtitle: switch (last) {
          TextMessage(:final text) => text,
          PhotoMessage() => t('common.photo'),
          OrderMessage() => t('order.title'),
          CallMessage(:final duration) => t('chat.callLog', {
            'duration': t.callDuration(duration),
          }),
        },
        subtitleMaxLines: 1,
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: AppSpacing.xxs,
          children: [
            Text(
              t.shortDate(last.time, now: DateTime.now()),
              style: AppText.small,
            ),
            if (chat.unread > 0)
              Semantics(
                label: t('chats.unread', {'count': chat.unread}),
                excludeSemantics: true,
                child: AppCountBadge(chat.unread),
              )
            else
              // Место под кружок, чтобы строки были одной высоты.
              const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
