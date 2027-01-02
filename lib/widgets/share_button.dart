import 'package:flutter/material.dart';

import '../data/share.dart';
import '../l10n/formats.dart';
import '../l10n/master_labels.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../models/work.dart';
import '../ui_kit/ui_kit.dart';

/// Рассказать о мастере, а с [work] о его работе.
class ShareButton extends StatelessWidget {
  const ShareButton(this.master, {super.key, this.work});

  final Master master;
  final Work? work;

  String _text(Translations t) {
    final work = this.work;
    final rating = master.rating;
    return [
      if (work != null)
        '${work.title}, ${t('common.price', {'price': t.amount(work.price)})}',
      '${master.name}. ${t.masterInfo(master)}',
      if (rating != null)
        '★ ${t.rating(rating)}, '
            '${t('common.reviews', {'count': master.reviewsCount})}',
      if (work == null)
        t('common.priceFrom', {'price': t.amount(master.priceFrom)}),
      t('share.from'),
    ].join('\n');
  }

  Future<void> _share(BuildContext context) async {
    final t = context.t;
    final box = context.findRenderObject()! as RenderBox;
    final isCopied = await shareText(
      _text(t),
      from: box.localToGlobal(Offset.zero) & box.size,
    );
    if (isCopied && context.mounted) {
      showAppMessage(context, t('share.copied'));
    }
  }

  @override
  Widget build(BuildContext context) => AppIconButton(
    icon: AppIcons.share,
    label: context.t('common.share'),
    onPressed: () => _share(context),
  );
}
