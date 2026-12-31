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
              onTap: () => onSelected(trade),
            ),
          _TradeTile(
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

class _TradeTile extends StatelessWidget {
  const _TradeTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: highlighted
            ? context.colors.primarySoft
            : context.colors.surface,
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
                style: context.text.tiny.copyWith(
                  color: highlighted
                      ? context.colors.onPrimarySoft
                      : context.colors.ink,
                  fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
