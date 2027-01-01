import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/master_form.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/avatar_field.dart';
import '../../widgets/point_field.dart';
import '../../widgets/trade_chips.dart';
import '../new_work/new_work_screen.dart';
import '../profile/profile_screen.dart';
import '../zone/zone_screen.dart';

/// Анкета мастера, первый шаг из трёх. Дальше идут первая работа
/// ([NewWorkScreen]) и куда он выезжает ([ZoneScreen]), их можно пропустить.
/// Ответы сразу попадают в [session], «Назад» ничего не теряет.
/// На сервер анкета уходит целиком по кнопке.
class MasterFormScreen extends StatefulWidget {
  const MasterFormScreen({super.key});

  @override
  State<MasterFormScreen> createState() => _MasterFormScreenState();
}

class _MasterFormScreenState extends State<MasterFormScreen> {
  MasterForm get _form => session.masterForm;

  late final _name = TextEditingController(text: _form.fullName);
  late final _districts = TextEditingController(text: _form.districts);

  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _districts.dispose();
    super.dispose();
  }

  void _set(MasterForm form) => setState(() => session.masterForm = form);

  Future<void> _next() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    try {
      await session.saveMasterForm(_form);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppMessage(context, context.t.error(error));
      return;
    }
    if (!mounted) return;
    // Под новой работой лежит зона, под ней кабинет: к следующему ведут
    // и «Назад», и «Выложить», и «Пропустить».
    Navigator.of(context)
      ..pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
        (route) => route.isFirst,
      )
      ..push(
        MaterialPageRoute<void>(
          builder: (_) => const ZoneScreen(isOffer: true),
        ),
      )
      ..push(MaterialPageRoute<void>(builder: (_) => const NewWorkScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('masterForm.title'),
      bottom: AppButton(
        label: t('masterForm.next'),
        loading: _saving,
        // Пока заполнено не всё, кнопка неактивна.
        onPressed: _form.isComplete ? _next : null,
      ),
      children: [
        const AppSteps(current: 1, total: 3),
        AppSection(
          title: t('masterForm.trades'),
          child: TradeChips(form: _form, onChanged: _set),
        ),
        AppSection(
          title: t('masterForm.experience'),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final experience in Experience.values)
                AppChip(
                  label: experience.range ?? t(experience.labelKey!),
                  selected: _form.experience == experience,
                  onTap: () => _set(_form.copyWith(experience: experience)),
                ),
            ],
          ),
        ),
        if (session.isSignedIn)
          AvatarField(name: _form.fullName, forMaster: true),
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
        PointField(
          label: t('masterForm.point'),
          hint: t('masterForm.pointHint'),
          point: _form.point,
          onChanged: (point) => _set(_form.copyWith(point: () => point)),
        ),
        AppAmountField(
          label: t('field.priceFrom'),
          value: _form.priceFrom,
          onChanged: (value) => _set(_form.copyWith(priceFrom: () => value)),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            AppAmountField(
              label: t('field.hourPrice'),
              value: _form.hourPrice,
              onChanged: (value) =>
                  _set(_form.copyWith(hourPrice: () => value)),
            ),
            Text(t('masterForm.hourPriceHint'), style: context.text.caption),
          ],
        ),
      ],
    );
  }
}
