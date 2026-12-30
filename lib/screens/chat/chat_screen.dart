import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/chats.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import 'chat_view.dart';

/// Переписка с мастером отдельным экраном. С одним мастером она всегда одна.
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: ChatView(
          chat: chats.withMaster(master),
          leading: const AppBackButton(),
        ),
      ),
    );
  }
}
