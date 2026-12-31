import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/calls.dart';
import '../../l10n/formats.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';
import '../chat/chat_screen.dart';

/// Экран идущего звонка. Не имя маршрута: оно попало бы в адрес браузера.
Route<void>? _callRoute;

/// Звонит мастеру. Если звонок уже идёт, возвращает к нему:
/// из чата, открытого во время звонка, второй не начинается.
void openCall(BuildContext context, Master master) {
  FocusManager.instance.primaryFocus?.unfocus();
  final navigator = Navigator.of(context);
  if (calls.master != null) {
    navigator.popUntil((route) => route == _callRoute || route.isFirst);
    return;
  }
  calls.start(master);
  final route = MaterialPageRoute<void>(
    builder: (_) => CallScreen(master: master),
  );
  _callRoute = route;
  navigator.push(route);
}

/// Экран звонка, открывать через [openCall]. Сам звонок ненастоящий,
/// заглушка в `lib/data/calls.dart`.
///
/// Закрыли экран: звонок закончился. Из чата поверх него звонок продолжается.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.master});

  final Master master;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => calls.tick());
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _openChat() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ChatScreen(ChatPeer.master(widget.master)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // На низком экране (телефон на боку) мастер слева, кнопки справа.
    final isLow = MediaQuery.sizeOf(context).height < 480;

    return PopScope(
      // Срабатывает и от «Завершить», и от системного «Назад».
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        _timer.cancel();
        calls.end();
      },
      child: AnnotatedRegion(
        value: AppSystemBars.brand(context),
        child: Scaffold(
          backgroundColor: context.colors.brand,
          body: SafeArea(
            left: false,
            right: false,
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: AppContent(
                      maxWidth: isLow ? AppWidth.page : AppWidth.call,
                      child: isLow
                          ? Row(
                              spacing: AppSpacing.section,
                              children: [
                                Expanded(child: _person(avatarSize: 96)),
                                Expanded(child: _controls()),
                              ],
                            )
                          : _column(constraints.maxHeight),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _column(double height) => Padding(
    padding: EdgeInsets.only(
      // Доли из макета: 132 сверху и 56 снизу на высоте 844.
      top: height * 0.11,
      bottom: height * 0.04,
    ),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: height * 0.85),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: AppSpacing.section,
        children: [_person(avatarSize: 136), _controls()],
      ),
    ),
  );

  Widget _person({required double avatarSize}) {
    final t = context.t;
    final trades = t.masterTrades(widget.master).join(', ');
    return Column(
      children: [
        MasterAvatar(widget.master, size: avatarSize),
        const SizedBox(height: AppSpacing.xl),
        Semantics(
          header: true,
          child: Text(
            widget.master.name,
            textAlign: TextAlign.center,
            style: context.text.display.copyWith(
              color: context.colors.onBrand,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trades.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            trades,
            textAlign: TextAlign.center,
            style: context.text.input.copyWith(
              color: context.colors.onBrandSoft,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        ListenableBuilder(
          listenable: calls,
          builder: (context, _) => Text(
            t.clock(calls.elapsed, padded: true),
            style: context.text.section.copyWith(
              color: context.colors.onBrand,
              fontWeight: FontWeight.w600,
              // Цифры одной ширины, иначе время дрожит.
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _controls() {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: calls,
          builder: (context, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _CallButton(
                  icon: calls.microphone
                      ? AppIcons.microphone
                      : AppIcons.microphoneOff,
                  label: t('call.microphone'),
                  on: calls.microphone,
                  highlighted: !calls.microphone,
                  onTap: calls.toggleMicrophone,
                ),
              ),
              Expanded(
                child: _CallButton(
                  icon: AppIcons.speaker,
                  label: t('call.speaker'),
                  on: calls.speaker,
                  highlighted: calls.speaker,
                  onTap: calls.toggleSpeaker,
                ),
              ),
              Expanded(
                child: _CallButton(
                  icon: AppIcons.chat,
                  label: t('call.chat'),
                  onTap: _openChat,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.section),
        AppButton(
          kind: AppButtonKind.danger,
          label: t('call.end'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Кнопка звонка: иконка в квадрате и подпись.
class _CallButton extends StatelessWidget {
  const _CallButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.on,
    this.highlighted = false,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback onTap;

  /// Включено или нет, для экранного диктора. null, если это не переключатель.
  final bool? on;

  /// Белая: не так, как в начале звонка.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: on,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Column(
          spacing: AppSpacing.sm,
          children: [
            Ink(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: highlighted
                    ? context.colors.onBrand
                    : context.colors.brandDark,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Center(
                child: AppIcon(
                  icon,
                  size: 28,
                  color: highlighted
                      ? context.colors.brandDark
                      : context.colors.onBrand,
                ),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: context.text.caption.copyWith(
                color: context.colors.onBrand,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
