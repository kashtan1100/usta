import 'package:flutter/material.dart';

import '../../data/calls.dart';
import '../../data/chats.dart';
import '../../l10n/formats.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/photo_picker.dart';
import '../call/call_screen.dart';
import '../work/work_screen.dart';
import 'message_bubble.dart';

/// Переписка: шапка с мастером, сообщения и поле ввода.
///
/// Стоит на экране чата, а на компьютере ещё и рядом со списком.
/// Для другого чата нужен другой [key].
class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.chat, this.leading});

  final Chat chat;

  /// Кнопка «Назад», если чат открыт отдельным экраном.
  final Widget? leading;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  late final _input = TextEditingController(text: _chat.draft);
  final _scroll = ScrollController();

  Chat get _chat => widget.chat;

  @override
  void initState() {
    super.initState();
    chats.addListener(_onChanged);
    // Не сразу: список чатов в этот момент ещё строится.
    WidgetsBinding.instance.addPostFrameCallback((_) => chats.markRead(_chat));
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
    setState(() {});
  }

  void _send() {
    chats.sendDraft(_chat);
    _showLast();
  }

  Future<void> _sendPhoto() async {
    final photo = await pickPhoto(context);
    if (photo == null || !mounted) return;
    chats.sendPhoto(_chat, photo);
    _showLast();
  }

  void _showLast() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openWork() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WorkScreen(master: _chat.master, work: _chat.work!),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Header(chat: _chat, leading: widget.leading),
      Expanded(child: _messages()),
      _inputBar(),
    ],
  );

  Widget _messages() {
    final t = context.t;
    final now = DateTime.now();
    final work = _chat.work;
    final messages = _chat.messages;

    final items = <Widget>[
      if (work != null)
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          onTap: _openWork,
          child: Row(
            spacing: AppSpacing.lg,
            children: [
              SizedBox(
                width: 60,
                child: AppImage(
                  work.image,
                  height: 60,
                  radius: AppRadius.image,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('chat.aboutWork'), style: AppText.small),
                    Text(
                      work.title,
                      style: AppText.button.copyWith(color: AppColors.ink),
                    ),
                  ],
                ),
              ),
              const AppIcon(
                AppIcons.next,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      if (messages.isEmpty)
        AppEmpty(
          icon: AppIcons.chat,
          title: t('chat.empty'),
          hint: t('chat.emptyHint'),
        ),
      for (final (index, message) in messages.indexed) ...[
        if (index == 0 ||
            !DateUtils.isSameDay(messages[index - 1].time, message.time))
          Text(
            t.day(message.time, now: now),
            style: AppText.small,
            textAlign: TextAlign.center,
          ),
        MessageBubble(message),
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

  Widget _inputBar() {
    final t = context.t;
    return AppBottomBar(
      child: Row(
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
              onChanged: (text) => chats.setDraft(_chat, text),
              onSubmitted: _send,
            ),
          ),
          AppIconButton(
            icon: AppIcons.send,
            label: t('chat.send'),
            kind: AppIconButtonKind.primary,
            size: AppSizes.message,
            onPressed: _chat.draft.trim().isEmpty ? null : _send,
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.chat, required this.leading});

  final Chat chat;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final master = chat.master;
    return Material(
      color: AppColors.surface,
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
              MasterAvatar(master, size: 44),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(master.name, style: AppText.name),
                    ),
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
                        style: AppText.small,
                      ),
                    ),
                  ],
                ),
              ),
              AppIconButton(
                icon: AppIcons.phone,
                label: t('master.call'),
                kind: AppIconButtonKind.secondary,
                size: AppSizes.message,
                onPressed: () => openCall(context, master),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
