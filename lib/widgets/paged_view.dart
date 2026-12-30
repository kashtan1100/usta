import 'package:flutter/material.dart';

import '../data/paged.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Длинный список с сервера: сам показывает «загружаем», «нет связи»,
/// [empty] и кнопку «Показать ещё».
class PagedView<T> extends StatelessWidget {
  const PagedView({
    super.key,
    required this.list,
    required this.itemBuilder,
    required this.empty,
    this.minItemWidth = 330,
  });

  final PagedList<T> list;
  final Widget Function(T item) itemBuilder;

  /// Обычно `AppEmpty`.
  final Widget empty;

  /// Уже этого карточка не бывает, на широком экране их несколько в ряд.
  final double minItemWidth;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (context, _) {
      final t = context.t;
      final items = list.items;
      final error = list.error;
      if (items.isEmpty) {
        if (error != null) {
          return AppEmpty(
            icon: AppIcons.offline,
            title: t.error(error),
            hint: t('error.retryHint'),
            action: AppButton(label: t('common.retry'), onPressed: list.more),
          );
        }
        return list.hasMore ? AppLoading(label: t('common.loading')) : empty;
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          AppGrid(
            minItemWidth: minItemWidth,
            gap: AppSpacing.lg,
            rowGap: AppSpacing.lg,
            children: [for (final item in items) itemBuilder(item)],
          ),
          if (error != null) AppErrorText(t.error(error)),
          if (list.hasMore)
            AppButton(
              label: t(error == null ? 'common.showMore' : 'common.retry'),
              kind: AppButtonKind.secondary,
              loading: list.loading,
              onPressed: list.more,
            ),
        ],
      );
    },
  );
}
