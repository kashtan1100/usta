import 'package:flutter/material.dart';

import '../../data/catalog.dart';
import '../../data/chats.dart';
import '../../data/session.dart';
import '../../l10n/chat_labels.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../models/master.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/conversation_view.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/photo_picker.dart';
import '../../widgets/work_row.dart';
import '../call/call_screen.dart';
import '../login/phone_screen.dart';
import '../work/work_screen.dart';

/// Переписка клиента и мастера. Стоит на экране чата, а на компьютере ещё
/// и рядом со списком. Для другого чата нужен другой [key].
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
  bool get _toMe => widget.peer.toMe;

  /// Мастер в этой переписке. null, если его ещё не загрузили.
  Master? get _master =>
      _toMe ? session.ownMaster : catalog.byId(widget.peer.id);

  @override
  void initState() {
    super.initState();
    // Мастер мог убрать все работы: в каталоге его нет.
    if (!_toMe) catalog.ensure(widget.peer.id);
  }

  /// Набранное остаётся в поле, пока человек входит.
  Future<bool> _signedIn() async => await requireSignIn(context) && mounted;

  Future<bool> _send(Chat chat) async {
    if (!await _signedIn()) return false;
    chats.sendDraft(chats.of(widget.peer), work: widget.work);
    return true;
  }

  Future<bool> _sendPhoto(Chat chat) async {
    if (!await _signedIn()) return false;
    if (!mounted) return false;
    final photo = await pickPhoto(context);
    if (photo == null || !mounted) return false;
    chats.sendPhoto(chats.of(widget.peer), photo, work: widget.work);
    return true;
  }

  @override
  Widget build(BuildContext context) => ConversationView<Chat>(
    store: chats,
    find: () => chats.of(widget.peer),
    listenTo: catalog,
    header: _header,
    about: _about,
    empty: () => AppEmpty(
      icon: AppIcons.chat,
      title: context.t('chat.empty'),
      hint: context.t(_toMe ? 'chat.emptyToMeHint' : 'chat.emptyHint'),
    ),
    onSend: _send,
    onPhoto: _sendPhoto,
    onRetry: (_) => _signedIn(),
  );

  Widget _header(Chat chat) {
    final t = context.t;
    final peer = chat.peer;
    final master = _master;
    final name = t.peerName(peer);
    return ConversationHeader(
      leading: widget.leading,
      picture: MasterAvatar.peer(peer, name: name, size: 44),
      title: name,
      subtitle: _toMe
          ? t('booking.client')
          : master == null
          ? null
          : [
              ...t.masterTrades(master),
              if (master.online) t('chat.online'),
            ].join(', '),
      action: AppIconButton(
        icon: AppIcons.phone,
        label: t('master.call'),
        kind: AppIconButtonKind.secondary,
        size: AppSizes.message,
        onPressed: () => openCall(context, peer, inChat: true),
      ),
    );
  }

  /// Работа, о которой спрашивают.
  Widget? _about(Chat chat) {
    final work = widget.work ?? chat.work;
    final master = _master;
    if (work == null) return null;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: master == null
          ? null
          : () => openScreen(context, WorkScreen(master: master, work: work)),
      child: WorkRow(
        work: work,
        caption: context.t(_toMe ? 'chat.aboutMyWork' : 'chat.aboutWork'),
        arrow: master != null,
      ),
    );
  }
}
