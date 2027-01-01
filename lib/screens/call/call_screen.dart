import 'package:flutter/material.dart';

import '../../data/calls.dart';
import '../../data/call_voice.dart';
import '../../data/catalog.dart';
import '../../l10n/call_labels.dart';
import '../../l10n/chat_labels.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/call.dart';
import '../../models/chat.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';
import '../login/phone_screen.dart';

/// Звонит собеседнику, гостя сначала просит войти. Если звонок уже идёт,
/// возвращает к нему. [inChat]: нажали в самой переписке с ним.
Future<void> openCall(
  BuildContext context,
  ChatPeer peer, {
  bool inChat = false,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  if (!await requireSignIn(context)) return;
  await calls.start(peer, inChat: inChat);
}

/// Экран звонка: вызов, входящий, разговор и чем всё кончилось.
/// Показывает его `CallHost` поверх остальных экранов.
class CallScreen extends StatelessWidget {
  const CallScreen({super.key, required this.onChat});

  /// Открыть переписку, не заканчивая разговор.
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([calls, catalog]),
    builder: (context, _) {
      final peer = calls.peer;
      if (peer == null) return const SizedBox.shrink();
      // На низком экране (телефон на боку) человек слева, кнопки справа.
      final isLow = MediaQuery.sizeOf(context).height < 480;
      return AnnotatedRegion(
        value: AppSystemBars.brand(context),
        child: Material(
          color: context.colors.brand,
          child: SafeArea(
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
                                Expanded(
                                  child: _person(context, peer, avatarSize: 96),
                                ),
                                Expanded(child: _controls(context)),
                              ],
                            )
                          : _column(context, peer, constraints.maxHeight),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _column(BuildContext context, ChatPeer peer, double height) => Padding(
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
        children: [_person(context, peer, avatarSize: 136), _controls(context)],
      ),
    ),
  );

  Widget _person(
    BuildContext context,
    ChatPeer peer, {
    required double avatarSize,
  }) {
    final t = context.t;
    final name = t.peerName(peer);
    final master = peer.toMe ? null : catalog.byId(peer.id);
    final who = peer.toMe
        // Имени нет: «Клиент» уже стоит вместо него.
        ? (peer.name.isEmpty ? '' : t('booking.client'))
        : master == null
        ? t('booking.master')
        : t.masterTrades(master).join(', ');
    final hint = t.callHint(calls);
    return Column(
      children: [
        MasterAvatar.person(id: peer.id, name: name, size: avatarSize),
        const SizedBox(height: AppSpacing.xl),
        Semantics(
          header: true,
          child: Text(
            name,
            textAlign: TextAlign.center,
            style: context.text.display.copyWith(
              color: context.colors.onBrand,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (who.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            who,
            textAlign: TextAlign.center,
            style: context.text.input.copyWith(
              color: context.colors.onBrandSoft,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Semantics(
          // Время каждую секунду вслух не читаем, остальное сразу.
          liveRegion: calls.state != CallState.talking || calls.reconnecting,
          child: Text(
            t.callStatus(calls),
            textAlign: TextAlign.center,
            style: context.text.section.copyWith(
              color: context.colors.onBrand,
              fontWeight: FontWeight.w600,
              // Цифры одной ширины, иначе время дрожит.
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (hint != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: context.text.body.copyWith(
              color: context.colors.onBrandSoft,
            ),
          ),
        ],
      ],
    );
  }

  Widget _controls(BuildContext context) {
    final t = context.t;
    if (calls.isIncoming) {
      return Row(
        spacing: AppSpacing.md,
        children: [
          Expanded(
            child: AppButton(
              kind: AppButtonKind.danger,
              label: t('call.decline'),
              onPressed: calls.end,
            ),
          ),
          Expanded(
            child: AppButton(
              kind: AppButtonKind.onBrand,
              icon: AppIcons.phone,
              label: t('call.accept'),
              onPressed: calls.accept,
            ),
          ),
        ],
      );
    }
    if (calls.state == CallState.ended) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          AppButton(
            kind: AppButtonKind.onBrand,
            icon: AppIcons.chat,
            label: t('master.message'),
            onPressed: onChat,
          ),
          AppButton(
            kind: AppButtonKind.onBrand,
            label: t('call.close'),
            onPressed: calls.dismiss,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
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
            if (canChooseSpeaker)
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
                onTap: onChat,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.section),
        AppButton(
          kind: AppButtonKind.danger,
          label: t('call.end'),
          onPressed: calls.end,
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
