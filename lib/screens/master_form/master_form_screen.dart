import 'package:flutter/material.dart';

import '../../data/session.dart';
import '../../l10n/translations.dart';
import '../../models/master_form.dart';
import '../../models/trade.dart';
import '../../ui_kit/ui_kit.dart';

/// Анкета мастера, первый шаг из трёх. Дальше идут работы (NewWork.html).
/// Ответы сразу попадают в [session], «Назад» ничего не теряет.
class MasterFormScreen extends StatefulWidget {
  const MasterFormScreen({super.key});

  @override
  State<MasterFormScreen> createState() => _MasterFormScreenState();
}

class _MasterFormScreenState extends State<MasterFormScreen> {
  MasterForm get _form => session.masterForm;

  late final _name = TextEditingController(text: _form.fullName);
  late final _districts = TextEditingController(text: _form.districts);

  @override
  void dispose() {
    _name.dispose();
    _districts.dispose();
    super.dispose();
  }

  void _set(MasterForm form) => setState(() => session.masterForm = form);

  void _toggleTrade(Trade trade) {
    final trades = {..._form.trades};
    if (!trades.remove(trade)) trades.add(trade);
    _set(_form.copyWith(trades: trades));
  }

  void _next() {
    // TODO: открывать новую работу (NewWork.html). Пока её нет, на главную.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('masterForm.title'),
      bottom: AppButton(
        label: t('masterForm.next'),
        // Пока заполнено не всё, кнопка неактивна.
        onPressed: _form.isComplete ? _next : null,
      ),
      children: [
        const AppSteps(current: 1, total: 3),
        _chips(t('masterForm.trades'), [
          for (final trade in Trade.values)
            AppChip(
              label: t(trade.labelKey),
              selected: _form.trades.contains(trade),
              onTap: () => _toggleTrade(trade),
            ),
          AppChip(
            label: t('common.other'),
            selected: _form.otherTrade,
            onTap: () => _set(_form.copyWith(otherTrade: !_form.otherTrade)),
          ),
        ]),
        _chips(t('masterForm.experience'), [
          for (final experience in Experience.values)
            AppChip(
              label: experience.range ?? t(experience.labelKey!),
              selected: _form.experience == experience,
              onTap: () => _set(_form.copyWith(experience: experience)),
            ),
        ]),
        AppTextField(
          label: t('field.fullName'),
          controller: _name,
          keyboardType: TextInputType.name,
          autofillHints: const [AutofillHints.name],
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (text) => _set(_form.copyWith(fullName: text)),
        ),
        AppTextField(
          label: t('masterForm.districts'),
          controller: _districts,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (text) => _set(_form.copyWith(districts: text)),
        ),
        AppAmountField(
          label: t('field.priceFrom'),
          value: _form.priceFrom,
          onChanged: (value) => _set(_form.copyWith(priceFrom: () => value)),
        ),
      ],
    );
  }

  Widget _chips(String title, List<Widget> chips) => AppSection(
    title: title,
    child: Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: chips,
    ),
  );
}
