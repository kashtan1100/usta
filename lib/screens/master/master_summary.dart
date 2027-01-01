import 'package:flutter/material.dart';

import '../../data/places.dart';
import '../../data/session.dart';
import '../../l10n/formats.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../models/master.dart';
import '../../models/nearby.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/accepts_note.dart';
import '../../widgets/master_avatar.dart';
import '../call/call_screen.dart';
import '../chat/chat_screen.dart';

/// Имя, показатели, описание и кнопки связи.
class MasterSummary extends StatelessWidget {
  const MasterSummary({super.key, required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final rating = master.rating;
    final experience = t.masterExperience(master);
    final isOwn = session.isOwn(master);
    final stats = [
      if (rating != null)
        AppStat(
          value: t.rating(rating),
          label: t('common.reviews', {'count': master.reviewsCount}),
        ),
      AppStat(
        value: '${master.worksCount}',
        label: t.word('common.works', master.worksCount),
      ),
      if (experience != null)
        AppStat(value: experience, label: t('master.experience')),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Row(
          spacing: 14,
          children: [
            MasterAvatar(master, size: 68),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(master.name, style: context.text.title),
                  Text(
                    t.masterInfo(master),
                    style: context.text.body.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                  if (!isOwn) _Distance(master),
                ],
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [for (final stat in stats) Expanded(child: stat)],
        ),
        if (!AcceptsNote.isEmpty(master)) AcceptsNote(master),
        if (master.hourPrice case final price?)
          Text(
            t('master.hourPrice', {'price': t.sum(price)}),
            style: context.text.label,
          ),
        if (master.about.isNotEmpty)
          Text(master.about, style: context.text.body),
        Row(
          spacing: AppSpacing.md,
          children: [
            Expanded(
              child: AppButton(
                kind: AppButtonKind.secondary,
                icon: AppIcons.phone,
                label: t('master.call'),
                onPressed: isOwn
                    ? null
                    : () => openCall(context, ChatPeer.master(master)),
              ),
            ),
            Expanded(
              child: AppButton(
                kind: AppButtonKind.secondary,
                icon: AppIcons.chat,
                label: t('master.message'),
                onPressed: isOwn
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ChatScreen(ChatPeer.master(master)),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// «≈ 3 км от места «Дом»». Пусто, если места не выбрано.
class _Distance extends StatelessWidget {
  const _Distance(this.master);

  final Master master;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: places,
    builder: (context, _) {
      final t = context.t;
      final place = places.current;
      final distance = masterDistance(master, place?.point);
      if (distance == null) return const SizedBox.shrink();
      return Text(
        t('master.fromPlace', {
          'distance': t.distance(distance),
          'place': place!.label,
        }),
        style: context.text.caption,
      );
    },
  );
}
