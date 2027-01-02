import 'package:flutter/material.dart';

import '../../data/chats.dart';
import '../../data/session.dart';
import '../../data/support.dart';
import '../../l10n/chat_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/last_message_mark.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/not_loaded.dart';
import '../../widgets/sign_in_prompt.dart';
import '../../widgets/support_card.dart';
import '../chat/chat_screen.dart';
import '../chat/chat_view.dart';

/// Список переписок. Показывается внутри главной, рядом с её меню, она же
/// его и обновляет.
///
/// У кого есть анкета мастера, видит две вкладки, как в записях: с клиентами
/// и с мастерами. Открыта та, что подходит роли.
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
  /// Выбранная вкладка. null: какая подходит роли.
  bool? _toMe;

  /// Открытый справа, только на компьютере.
  ChatPeer? _selected;

  void _open(ChatPeer peer) {
    if (AppLayout.of(context).isDesktop) {
      setState(() => _selected = peer);
      return;
    }
    openScreen(context, ChatScreen(peer));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([chats, session, support]),
    builder: (context, _) {
      final isMaster = session.ownMaster != null;
      final toMe = isMaster && (_toMe ?? session.role == UserRole.master);
      final list = chats.list(toMe: toMe);
      final isDesktop = AppLayout.of(context).isDesktop;
      if (list.isEmpty || !isDesktop) return _list(list, isMaster, toMe);

      final selected = _selected?.toMe == toMe ? _selected : null;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 380,
            child: _list(list, isMaster, toMe, selected: selected),
          ),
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
                : ChatView(key: ValueKey(selected), peer: selected),
          ),
        ],
      );
    },
  );

  Widget _list(
    List<Chat> list,
    bool isMaster,
    bool toMe, {
    ChatPeer? selected,
  }) {
    final t = context.t;
    String tab(String key, int unread) =>
        [t(key), if (unread > 0) '$unread'].join(', ');
    return AppTabPage(
      title: t('nav.chats'),
      maxWidth: AppWidth.form,
      children: [
        // Ответы поддержки ищут здесь же. Обращений нет: не мешаем.
        if (support.list.isNotEmpty) const SupportCard(isLive: false),
        if (isMaster)
          AppSegmented(
            labels: [
              tab('chats.toMe', chats.unread(toMe: true)),
              tab('chats.mine', chats.unread(toMe: false)),
            ],
            selected: toMe ? 0 : 1,
            onChanged: (index) => setState(() => _toMe = index == 0),
          ),
        _content(list, toMe, selected),
      ],
    );
  }

  Widget _content(List<Chat> list, bool toMe, ChatPeer? selected) {
    final t = context.t;
    if (!session.isSignedIn) {
      return SignInPrompt(
        icon: AppIcons.chat,
        title: t('chats.guest'),
        hint: t('chats.guestHint'),
      );
    }
    final error = chats.error;
    if (list.isEmpty && !chats.isLoaded) {
      return NotLoaded(error: error, onRetry: chats.load);
    }
    if (list.isEmpty) {
      return AppEmpty(
        icon: AppIcons.chat,
        title: t('chats.empty'),
        hint: t(toMe ? 'chats.emptyToMeHint' : 'chats.emptyHint'),
        action: toMe
            ? null
            : AppButton(
                label: t('chats.findMaster'),
                onPressed: widget.onFindMaster,
              ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        // Показываем прежние, но честно говорим, что они не свежие.
        if (error != null) AppErrorText(t.error(error)),
        for (final chat in list)
          _ChatRow(
            chat: chat,
            selected: chat.peer == selected,
            onTap: () => _open(chat.peer),
          ),
        if (chats.hasMore(toMe: toMe))
          AppButton(
            label: t('common.showMore'),
            kind: AppButtonKind.secondary,
            onPressed: chats.loadMore,
          ),
      ],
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
    final last = chat.last!;
    final name = t.peerName(chat.peer);
    return AppCard(
      onTap: onTap,
      selected: selected,
      child: AppListRow(
        leading: MasterAvatar.peer(chat.peer, name: name),
        title: name,
        subtitle: t.messageSummary(last),
        subtitleMaxLines: 1,
        trailing: LastMessageMark(time: last.time, unread: chat.unread),
      ),
    );
  }
}
