import 'package:flutter/material.dart';

import '../l10n/formats.dart';
import '../l10n/master_labels.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';
import 'master_avatar.dart';

/// Карточка вверху формы: какому мастеру заявка или о ком отзыв.
class MasterRow extends StatelessWidget {
  const MasterRow(this.master, {super.key});

  final Master master;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppCard(
      child: AppListRow(
        leading: MasterAvatar(master),
        title: master.name,
        subtitle: [
          ...t.masterTrades(master),
          t('common.priceFrom', {'price': t.amount(master.priceFrom)}),
        ].join(', '),
      ),
    );
  }
}
