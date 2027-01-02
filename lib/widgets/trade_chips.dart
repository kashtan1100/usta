import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../models/master_form.dart';
import '../models/trade.dart';
import '../ui_kit/ui_kit.dart';

/// Профессии из анкеты, можно выбрать несколько.
class TradeChips extends StatelessWidget {
  const TradeChips({super.key, required this.form, required this.onChanged});

  final MasterForm form;
  final ValueChanged<MasterForm> onChanged;

  void _toggle(Trade trade) {
    final trades = {...form.trades};
    if (!trades.remove(trade)) trades.add(trade);
    onChanged(form.copyWith(trades: trades));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final trade in Trade.values)
          AppChip(
            label: t(trade.labelKey),
            selected: form.trades.contains(trade),
            onTap: () => _toggle(trade),
          ),
        AppChip(
          label: t('common.other'),
          selected: form.otherTrade,
          onTap: () => onChanged(form.copyWith(otherTrade: !form.otherTrade)),
        ),
      ],
    );
  }
}

/// Сколько лет опыта, одно из готовых.
class ExperienceChips extends StatelessWidget {
  const ExperienceChips({
    super.key,
    required this.form,
    required this.onChanged,
  });

  final MasterForm form;
  final ValueChanged<MasterForm> onChanged;

  @override
  Widget build(BuildContext context) => AppChoiceChips(
    values: Experience.values,
    labelOf: (value) => value.range ?? context.t(value.labelKey!),
    isSelected: (value) => value == form.experience,
    onTap: (value) => onChanged(form.copyWith(experience: value)),
  );
}
