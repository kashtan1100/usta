import 'package:flutter/material.dart';

import '../data/conversation.dart';
import '../data/session.dart';
import '../l10n/error_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/chat.dart';
import '../ui_kit/ui_kit.dart';
import 'live_data.dart';
import 'message_bubble.dart';

/// Переписка: шапка, сообщения и поле ввода. Одна для чата с человеком
/// и для поддержки. Пока видна, обновляется сама и отмечает прочитанное.
///
/// Для другой переписки нужен другой [key].
class ConversationView<C extends Conversation> extends StatefulWidget {
  const ConversationView({
    super.key,
    required this.store,
    required this.find,
    this.listenTo,
    required this.header,
    this.about,
    required this.empty,
    this.note,
    required this.onSend,
    required this.onPhoto,
    this.onRetry,
    this.photoOf,
    this.maxLength = 1000,
    this.hint,
    this.bar,
  });

  final Conversations<C> store;

  /// Сама переписка. После выхода из аккаунта это уже другая.
  final C Function() find;

  /// Что ещё меняет шапку и карточку сверху.
  final Listenable? listenTo;

  /// Обычно [ConversationHeader].
  final Widget Function(C chat) header;

  /// Карточка перед первым сообщением: о чём речь.
  final Widget? Function(C chat)? about;

  /// Сообщений ещё нет.
  final Widget Function() empty;

  /// Строка над полем ввода.
  final Widget? Function(C chat)? note;

  /// Отправляют набранное. Ответ false: передумали, например входить.
  final Future<bool> Function(C chat) onSend;

  /// Выбирают и отправляют фото.
  final Future<bool> Function(C chat) onPhoto;

  /// Отправляют заново. null: сразу, без вопросов.
  final Future<bool> Function(C chat)? onRetry;

  /// Загруженное фото сообщения. null: в сообщении рисунок.
  final ImageProvider Function(Message message, {bool isLarge})? photoOf;
  final int maxLength;

  /// Подсказка в поле ввода. null: «Сообщение».
  final String Function(C chat)? hint;

  /// Что показать вместо поля ввода. Ответ null: само поле.
  final Widget? Function(C chat)? bar;

  @override
  State<ConversationView<C>> createState() => _ConversationViewState<C>();
}

class _ConversationViewState<C extends Conversation>
    extends State<ConversationView<C>> {
  late final _input = TextEditingController(text: _chat.draft);
  final _scroll = ScrollController();

  Conversations<C> get _store => widget.store;
  C get _chat => widget.find();

  @override
  void initState() {
    super.initState();
    _store.addListener(_onChanged);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _store.removeListener(_onChanged);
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
    if (_scroll.position.extentAfter < 200) _store.loadOlder(_chat);
  }

  Future<void> _send() async {
    if (_chat.draft.trim().isEmpty) return;
    if (await widget.onSend(_chat)) _showLast();
  }

  Future<void> _sendPhoto() async {
    if (await widget.onPhoto(_chat)) _showLast();
  }

  Future<void> _retry() async {
    if (await widget.onRetry?.call(_chat) ?? true) _store.retry(_chat);
  }

  void _showLast() {
    if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 2),
    load: () => _store.sync(_chat),
    child: ListenableBuilder(
      listenable: Listenable.merge([_store, session, widget.listenTo]),
      builder: (context, _) {
        final chat = _chat;
        if (chat.unread > 0 && isOnScreen(context)) {
          // Не сразу: список переписок в этот момент ещё строится.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _store.markRead(chat),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            widget.header(chat),
            Expanded(child: _messages(chat)),
            _inputBar(chat),
          ],
        );
      },
    ),
  );

  Widget _messages(C chat) {
    final t = context.t;
    final now = DateTime.now();
    final messages = chat.messages;
    final error = chat.error;
    final isLoading = session.isSignedIn && !chat.isLoaded;

    final items = <Widget>[
      if (chat.hasOlder)
        AppButton(
          label: t('common.showMore'),
          kind: AppButtonKind.secondary,
          loading: chat.loadingOlder,
          onPressed: () => _store.loadOlder(chat),
        )
      else
        ?widget.about?.call(chat),
      if (messages.isEmpty)
        if (isLoading && error != null)
          AppEmpty(
            icon: AppIcons.offline,
            title: t.error(error),
            hint: t('error.retryHint'),
            action: AppButton(
              label: t('common.retry'),
              onPressed: () => _store.sync(chat),
            ),
          )
        else if (isLoading)
          AppLoading(label: t('common.loading'))
        else
          widget.empty(),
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
          photoOf: widget.photoOf,
          onRetry: _retry,
          onDiscard: () => _store.discard(chat, message),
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

  Widget _inputBar(C chat) {
    final t = context.t;
    final error = chat.error;
    if (widget.bar?.call(chat) case final bar?) return AppBottomBar(child: bar);
    return AppBottomBar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          // Показываем прежние сообщения, но честно говорим, что новых не видно.
          if (error != null && chat.messages.isNotEmpty)
            AppErrorText(t.error(error)),
          ?widget.note?.call(chat),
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
                  hint: widget.hint?.call(chat) ?? t('chat.placeholder'),
                  controller: _input,
                  maxLength: widget.maxLength,
                  onChanged: (text) => _store.setDraft(chat, text),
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

/// Шапка переписки: «Назад», картинка, имя, подпись и кнопка справа.
class ConversationHeader extends StatelessWidget {
  const ConversationHeader({
    super.key,
    this.leading,
    required this.picture,
    required this.title,
    this.subtitle,
    this.action,
  });

  final Widget? leading;
  final Widget picture;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Material(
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
            picture,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, style: context.text.name),
                  ),
                  if (subtitle case final subtitle?)
                    Text(subtitle, style: context.text.small),
                ],
              ),
            ),
            ?action,
          ],
        ),
      ),
    ),
  );
}
