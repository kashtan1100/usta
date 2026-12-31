import 'dart:async';

import 'package:flutter/material.dart';

import '../data/session.dart';

/// Зовёт [load], пока экран с ним виден: сразу, потом каждые [every] и когда
/// приложение развернули. Закрытый другим экраном или спрятанный в соседнем
/// разделе ждёт. Без входа не зовёт.
class LiveData extends StatefulWidget {
  const LiveData({
    super.key,
    required this.every,
    required this.load,
    required this.child,
  });

  final Duration every;
  final VoidCallback load;
  final Widget child;

  @override
  State<LiveData> createState() => _LiveDataState();
}

class _LiveDataState extends State<LiveData> {
  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;
  int? _owner;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.every, (_) => _load());
    _lifecycle = AppLifecycleListener(onShow: _load);
    session.addListener(_onSession);
    // Не сразу: пока экран строится, сообщать об изменениях нельзя.
    scheduleMicrotask(_onSession);
  }

  @override
  void dispose() {
    _timer.cancel();
    _lifecycle.dispose();
    session.removeListener(_onSession);
    super.dispose();
  }

  /// Вошли или сменили аккаунт: ждать незачем.
  void _onSession() {
    if (!mounted) return;
    final owner = session.account?.id;
    if (owner == _owner) return;
    _owner = owner;
    if (owner != null) widget.load();
  }

  void _load() {
    if (!mounted || !session.isSignedIn) return;
    final state = WidgetsBinding.instance.lifecycleState;
    final isHidden =
        state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (isHidden || !isOnScreen(context)) return;
    widget.load();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Человек видит это место: сверху нет другого экрана, и раздел открыт.
bool isOnScreen(BuildContext context) =>
    (ModalRoute.of(context)?.isCurrent ?? true) && Visibility.of(context);
