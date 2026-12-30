import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/trade.dart';
import '../../ui_kit/ui_kit.dart';

/// Плитки профессий. Подсвечена та, что сейчас в поиске, без поиска: «Все».
class TradeGrid extends StatelessWidget {
  const TradeGrid({super.key, required this.query, required this.onSelected});

  final String query;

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
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          // 84 как в макете, но растёт вместе с размером шрифта в системе.
          mainAxisExtent: 68 + MediaQuery.textScalerOf(context).scale(16),
        ),
        children: [
          for (final trade in Trade.values)
            _TradeTile(
              icon: trade.icon,
              label: t(trade.labelKey),
              selected: query == t(trade.labelKey),
              onTap: () => onSelected(trade),
            ),
          _TradeTile(
            icon: AppIcons.more,
            label: t('common.all'),
            selected: query.isEmpty,
            onTap: () => onSelected(null),
          ),
        ],
      ),
    );
  }
}

class _TradeTile extends StatelessWidget {
  const _TradeTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppIcons icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.primaryLight : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: [
              AppIcon(icon, size: 28),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.tiny.copyWith(
                  color: selected ? AppColors.primaryDark : AppColors.ink,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
