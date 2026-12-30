import 'dart:async';

import 'package:flutter/material.dart';

import '../data/bookings.dart';
import '../data/session.dart';

/// Обновляет записи, пока экран с ним открыт: сразу, потом каждые пять секунд
/// и когда приложение развернули. Закрытый другим экраном ждёт.
class LiveBookings extends StatefulWidget {
  const LiveBookings({super.key, required this.child});

  final Widget child;

  @override
  State<LiveBookings> createState() => _LiveBookingsState();
}

class _LiveBookingsState extends State<LiveBookings> {
  static const _every = Duration(seconds: 5);

  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;
  int? _owner;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_every, (_) => _load());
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

  /// Вошли или сменили аккаунт: ждать пять секунд незачем.
  void _onSession() {
    final owner = session.account?.id;
    if (owner == _owner) return;
    _owner = owner;
    if (owner != null) bookings.load();
  }

  void _load() {
    if (!mounted) return;
    final state = WidgetsBinding.instance.lifecycleState;
    final isHidden =
        state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (isHidden || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    bookings.load();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
