import 'package:flutter/material.dart';

import '../../data/calls.dart';
import '../../data/catalog.dart';
import '../../data/chats.dart';
import '../../data/session.dart';
import '../../l10n/chat_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../models/master.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/live_data.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/photo_picker.dart';
import '../../widgets/work_row.dart';
import '../call/call_screen.dart';
import '../login/phone_screen.dart';
import '../work/work_screen.dart';
import 'message_bubble.dart';

/// Переписка: шапка с собеседником, сообщения и поле ввода. Пока видна,
/// обновляется сама и отмечает сообщения прочитанными.
///
/// Стоит на экране чата, а на компьютере ещё и рядом со списком.
/// Для другого чата нужен другой [key].
class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.peer, this.work, this.leading});

  final ChatPeer peer;

  /// О какой работе речь, если чат открыли из неё.
  final Work? work;

  /// Кнопка «Назад», если чат открыт отдельным экраном.
  final Widget? leading;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  late final _input = TextEditingController(text: _chat.draft);
  final _scroll = ScrollController();

  Chat get _chat => chats.of(widget.peer);

  @override
  void initState() {
    super.initState();
    chats.addListener(_onChanged);
    _scroll.addListener(_onScroll);
    // Мастер мог убрать все работы: в каталоге его нет.
    if (!widget.peer.toMe) catalog.ensure(widget.peer.id);
  }

  @override
  void dispose() {
    chats.removeListener(_onChanged);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    // Этот же чат может быть открыт ещё раз, поверх звонка.
    if (_input.text != _chat.draft) _input.text = _chat.draft;
  }

  /// Долистали почти до верха: загружаем, что было раньше.
  void _onScroll() {
    if (_scroll.position.extentAfter < 200) chats.loadOlder(_chat);
  }

  Future<void> _send() async {
    if (_chat.draft.trim().isEmpty) return;
    // Набранное остаётся в поле, пока человек входит.
    if (!await requireSignIn(context) || !mounted) return;
    chats.sendDraft(_chat, work: widget.work);
    _showLast();
  }

  Future<void> _sendPhoto() async {
    if (!await requireSignIn(context) || !mounted) return;
    final photo = await pickPhoto(context);
    if (photo == null || !mounted) return;
    chats.sendPhoto(_chat, photo, work: widget.work);
    _showLast();
  }

  Future<void> _retry() async {
    if (!await requireSignIn(context) || !mounted) return;
    chats.retry(_chat);
  }

  void _showLast() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 2),
    load: () => chats.sync(widget.peer),
    child: ListenableBuilder(
      listenable: Listenable.merge([chats, catalog, session]),
      builder: (context, _) {
        final chat = _chat;
        final master = chat.peer.toMe
            ? session.ownMaster
            : catalog.byId(chat.peer.id);
        if (chat.unread > 0 && isOnScreen(context)) {
          // Не сразу: список чатов в этот момент ещё строится.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => chats.markRead(chat),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(peer: chat.peer, master: master, leading: widget.leading),
            Expanded(child: _messages(chat, master)),
            _inputBar(chat),
          ],
        );
      },
    ),
  );

  Widget _messages(Chat chat, Master? master) {
    final t = context.t;
    final now = DateTime.now();
    final toMe = chat.peer.toMe;
    final work = widget.work ?? chat.work;
    final messages = chat.messages;
    final error = chat.error;
    final isLoading = session.isSignedIn && !chat.isLoaded;

    final items = <Widget>[
      if (chat.hasOlder)
        AppButton(
          label: t('common.showMore'),
          kind: AppButtonKind.secondary,
          loading: chat.loadingOlder,
          onPressed: () => chats.loadOlder(chat),
        )
      else if (work != null)
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          onTap: master == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WorkScreen(master: master, work: work),
                  ),
                ),
          child: WorkRow(
            work: work,
            caption: t(toMe ? 'chat.aboutMyWork' : 'chat.aboutWork'),
            arrow: master != null,
          ),
        ),
      if (messages.isEmpty)
        if (isLoading && error != null)
          AppEmpty(
            icon: AppIcons.offline,
            title: t.error(error),
            hint: t('error.retryHint'),
            action: AppButton(
              label: t('common.retry'),
              onPressed: () => chats.sync(widget.peer),
            ),
          )
        else if (isLoading)
          AppLoading(label: t('common.loading'))
        else
          AppEmpty(
            icon: AppIcons.chat,
            title: t('chat.empty'),
            hint: t(toMe ? 'chat.emptyToMeHint' : 'chat.emptyHint'),
          ),
      for (final (index, message) in messages.indexed) ...[
        if (index == 0 ||
            !DateUtils.isSameDay(messages[index - 1].time, message.time))
          Text(
            t.day(message.time, now: now),
            style: context.text.small,
            textAlign: TextAlign.center,
          ),
        MessageBubble(
          message,
          key: ValueKey(message.key ?? message.id),
          error: chat.sendError,
          onRetry: _retry,
          onDiscard: () => chats.discard(chat, message),
        ),
      ],
    ];

    // Список растёт снизу вверх: последнее сообщение видно всегда, и когда
    // открылась клавиатура. Пока сообщений мало, они стоят у шапки.
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.separated(
        controller: _scroll,
        reverse: true,
        shrinkWrap: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.page),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (_, index) => AppContent(
          maxWidth: AppWidth.form,
          child: items[items.length - 1 - index],
        ),
      ),
    );
  }

  Widget _inputBar(Chat chat) {
    final t = context.t;
    final error = chat.error;
    return AppBottomBar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          // Показываем прежние сообщения, но честно говорим, что новых не видно.
          if (error != null && chat.messages.isNotEmpty)
            AppErrorText(t.error(error)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: AppSpacing.sm,
            children: [
              AppIconButton(
                icon: AppIcons.plus,
                label: t('chat.addPhoto'),
                kind: AppIconButtonKind.muted,
                size: AppSizes.message,
                onPressed: _sendPhoto,
              ),
              Expanded(
                child: AppMessageField(
                  hint: t('chat.placeholder'),
                  controller: _input,
                  maxLength: 1000,
                  onChanged: (text) => chats.setDraft(chat, text),
                  onSubmitted: _send,
                ),
              ),
              AppIconButton(
                icon: AppIcons.send,
                label: t('chat.send'),
                kind: AppIconButtonKind.primary,
                size: AppSizes.message,
                onPressed: chat.draft.trim().isEmpty ? null : _send,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.peer,
    required this.master,
    required this.leading,
  });

  final ChatPeer peer;

  /// Мастер в этой переписке. null, если его ещё не загрузили.
  final Master? master;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final master = this.master;
    final name = t.peerName(peer);
    return Material(
      color: context.colors.surface,
      child: Padding(
        padding: EdgeInsets.only(
          top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
          bottom: AppSpacing.lg,
        ),
        child: AppContent(
          maxWidth: AppWidth.form,
          child: Row(
            spacing: AppSpacing.md,
            children: [
              ?leading,
              MasterAvatar.person(id: peer.id, name: name, size: 44),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(name, style: context.text.name),
                    ),
                    if (peer.toMe)
                      Text(t('booking.client'), style: context.text.small)
                    else if (master != null)
                      ListenableBuilder(
                        listenable: calls,
                        builder: (context, _) => Text(
                          // Чат открыли, не завершив звонок.
                          calls.master?.id == master.id
                              ? t('chat.callLog', {
                                  'duration': t.clock(calls.elapsed),
                                })
                              : [
                                  ...t.masterTrades(master),
                                  if (master.online) t('chat.online'),
                                ].join(', '),
                          style: context.text.small,
                        ),
                      ),
                  ],
                ),
              ),
              // Клиенту мастер пока только пишет: звонок ненастоящий.
              if (!peer.toMe)
                AppIconButton(
                  icon: AppIcons.phone,
                  label: t('master.call'),
                  kind: AppIconButtonKind.secondary,
                  size: AppSizes.message,
                  onPressed: master == null
                      ? null
                      : () => openCall(context, master),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
