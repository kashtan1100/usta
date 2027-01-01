import 'package:flutter/material.dart';

import '../data/calls.dart';
import '../data/page_closing.dart';
import '../l10n/call_labels.dart';
import '../l10n/chat_labels.dart';
import '../l10n/translations.dart';
import '../models/call.dart';
import '../screens/call/call_screen.dart';
import '../screens/chat/chat_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Навигатор приложения: экран звонка стоит над ним и открывает через него
/// переписку.
final appNavigator = GlobalKey<NavigatorState>();

/// Слушает звонки, пока приложение открыто. Стоит над `MaterialApp`: кнопку
/// «Назад» Android он должен получить раньше остальных экранов.
class CallListener extends StatefulWidget {
  const CallListener({super.key, required this.child});

  final Widget child;

  @override
  State<CallListener> createState() => _CallListenerState();
}

class _CallListenerState extends State<CallListener>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    calls.attach();
    onPageClosing(calls.leave);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    calls.detach();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) calls.leave();
  }

  @override
  Future<bool> didPopRoute() async {
    if (calls.peer == null || calls.minimized) return false;
    // На входящий нужно ответить кнопкой, разговор сворачивается.
    calls.state == CallState.ended ? calls.dismiss() : calls.minimize();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Показывает звонок поверх любого экрана. Не маршрут: экран под ним может
/// закрыться сам, например отправив форму, и закрыл бы вместо себя звонок.
///
/// Свёрнутый звонок это полоса сверху, нажать: вернуться.
class CallHost extends StatelessWidget {
  const CallHost({super.key, required this.child});

  final Widget child;

  void _openChat() {
    final peer = calls.peer!;
    final inChat = calls.inChat;
    calls.state == CallState.ended ? calls.dismiss() : calls.minimize();
    if (inChat) return;
    appNavigator.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => ChatScreen(peer)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: calls,
    child: child,
    builder: (context, child) {
      final isShown = calls.peer != null && !calls.minimized;
      final hasBar = calls.peer != null && calls.minimized;
      return Stack(
        fit: StackFit.expand,
        children: [
          // Под звонком экраны живут, но не видны: сообщения под ним
          // не станут прочитанными, а диктор их не читает.
          Visibility.maintain(
            visible: !isShown,
            child: ExcludeFocus(
              excluding: isShown,
              child: Column(
                children: [
                  if (hasBar) _CallBar(key: const ValueKey('bar')),
                  Expanded(
                    key: const ValueKey('app'),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: hasBar,
                      child: child!,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isShown) CallScreen(onChat: _openChat),
        ],
      );
    },
  );
}

/// Полоса свёрнутого разговора. Нажатие возвращает экран звонка.
class _CallBar extends StatelessWidget {
  const _CallBar({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final style = context.text.caption.copyWith(color: context.colors.onBrand);
    return Material(
      color: context.colors.brandButton,
      child: InkWell(
        onTap: calls.restore,
        child: Semantics(
          button: true,
          label: t('call.back'),
          child: SafeArea(
            bottom: false,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    AppIcon(
                      AppIcons.phone,
                      size: 20,
                      color: context.colors.onBrand,
                    ),
                    Expanded(
                      child: Text(
                        t.peerName(calls.peer!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    ),
                    Text(t.callStatus(calls), style: style),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
