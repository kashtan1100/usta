import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/trade.dart';
import '../../ui_kit/ui_kit.dart';

/// Плитки профессий, каждая открывает поиск. Подсвечена «Все», как в макете.
class TradeGrid extends StatelessWidget {
  const TradeGrid({super.key, required this.onSelected});

  /// null значит «Все».
  final ValueChanged<Trade?> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return LayoutBuilder(
      builder: (context, constraints) => GridView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          // Все восемь в один ряд, если помещаются с подписями.
          crossAxisCount: constraints.maxWidth < 720 ? 4 : 8,
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          // 84 как в макете, но растёт вместе с размером шрифта в системе.
          mainAxisExtent: 68 + MediaQuery.textScalerOf(context).scale(16),
        ),
        children: [
          for (final trade in Trade.values)
            AppIconTile(
              icon: trade.icon,
              label: t(trade.labelKey),
              onTap: () => onSelected(trade),
            ),
          AppIconTile(
            icon: AppIcons.more,
            label: t('common.all'),
            highlighted: true,
            onTap: () => onSelected(null),
          ),
        ],
      ),
    );
  }
}
