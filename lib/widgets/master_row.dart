import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/master_labels.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';
import 'accepts_note.dart';
import 'master_avatar.dart';
import 'zone_note.dart';

/// Короткая карточка: какому мастеру заявка, о ком отзыв, кто на карте.
/// С [onTap] видно и рейтинг, и едет ли он к клиенту, и берёт ли заявки: по ней
/// выбирают мастера.
class MasterRow extends StatelessWidget {
  const MasterRow(this.master, {super.key, this.onTap});

  final Master master;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final rating = master.rating;
    final row = AppListRow(
      leading: MasterAvatar(master),
      title: master.name,
      subtitle: [
        ...t.masterTrades(master),
        t('common.priceFrom', {'price': t.amount(master.priceFrom)}),
      ].join(', '),
      trailing: onTap == null || rating == null
          ? null
          : AppRating(t.rating(rating)),
    );
    return AppCard(
      onTap: onTap,
      child: onTap == null
          ? row
          : ZoneNote(
              master,
              child: AcceptsNote.isEmpty(master)
                  ? row
                  : Column(
                      spacing: AppSpacing.sm,
                      children: [row, AcceptsNote(master)],
                    ),
            ),
    );
  }
}
