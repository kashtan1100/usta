import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../data/reviews.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../ui_kit/ui_kit.dart';

/// Мастера с сервера. Сам показывает «загружаем» и «нет связи, повторить»,
/// [builder] вызывается, только когда список уже есть.
class CatalogView extends StatelessWidget {
  const CatalogView({super.key, required this.builder});

  final Widget Function(BuildContext context, List<Master> masters) builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([catalog, reviews]),
    builder: (context, _) {
      final t = context.t;
      if (catalog.masters != null) return builder(context, catalogMasters);
      final error = catalog.error;
      if (error == null) return AppLoading(label: t('common.loading'));
      return AppEmpty(
        icon: AppIcons.offline,
        title: t.error(error),
        hint: t('error.retryHint'),
        action: AppButton(label: t('common.retry'), onPressed: catalog.load),
      );
    },
  );
}
