import 'package:flutter/material.dart';

import '../../models/chat.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import 'chat_view.dart';

/// Переписка отдельным экраном. С одним человеком она всегда одна.
class ChatScreen extends StatelessWidget {
  const ChatScreen(this.peer, {super.key, this.work});

  final ChatPeer peer;

  /// О какой работе речь, если чат открыли из неё.
  final Work? work;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: ChatView(peer: peer, work: work, leading: const AppBackButton()),
      ),
    );
  }
}
