import 'package:flutter/material.dart';

import '../../data/staff/staff_people.dart';
import '../../l10n/translations.dart';
import '../../models/master_form.dart';
import '../../models/staff/person.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/trade_chips.dart';
import 'reason_form.dart';

/// Исправления: имя человека, анкета мастера и его работа. Что было и что
/// стало, остаётся в журнале.

class RenameForm extends StatefulWidget {
  const RenameForm(this.person, {super.key});

  final Person person;

  @override
  State<RenameForm> createState() => _RenameFormState();
}

class _RenameFormState extends State<RenameForm> {
  late final _name = TextEditingController(text: widget.person.name);
  bool _showError = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return ReasonForm(
      button: t('common.save'),
      check: () {
        setState(() => _showError = _name.text.trim().isEmpty);
        return !_showError;
      },
      send: (reason) async {
        await renamePerson(widget.person.id, _name.text.trim(), reason);
        return t('staff.done');
      },
      children: [
        AppTextField(
          label: t('account.name'),
          controller: _name,
          maxLength: 80,
          errorText: _showError ? t('profile.nameError') : null,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() => _showError = false),
        ),
      ],
    );
  }
}

/// Анкета мастера. Цен здесь нет: их назначает только он сам.
class MasterEditForm extends StatefulWidget {
  const MasterEditForm(this.id, this.master, {super.key});

  final int id;
  final PersonMaster master;

  @override
  State<MasterEditForm> createState() => _MasterEditFormState();
}

class _MasterEditFormState extends State<MasterEditForm> {
  late final _name = TextEditingController(text: widget.master.fullName);
  late final _districts = TextEditingController(text: widget.master.districts);
  late final _about = TextEditingController(text: widget.master.about);
  late MasterForm _form = MasterForm(
    trades: widget.master.trades.toSet(),
    otherTrade: widget.master.otherTrade,
    experience: widget.master.experience,
  );
  bool _showErrors = false;

  @override
  void dispose() {
    _name.dispose();
    _districts.dispose();
    _about.dispose();
    super.dispose();
  }

  bool get _hasTrade => _form.trades.isNotEmpty || _form.otherTrade;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String? error(bool wrong, String key) =>
        _showErrors && wrong ? t(key) : null;
    return ReasonForm(
      button: t('common.save'),
      check: () {
        setState(() => _showErrors = true);
        return _name.text.trim().isNotEmpty &&
            _districts.text.trim().isNotEmpty &&
            _hasTrade;
      },
      send: (reason) async {
        await editMaster(
          widget.id,
          fullName: _name.text.trim(),
          trades: _form.trades,
          otherTrade: _form.otherTrade,
          experience: _form.experience,
          districts: _districts.text.trim(),
          about: _about.text.trim(),
          reason: reason,
        );
        return t('staff.done');
      },
      children: [
        AppTextField(
          label: t('field.fullName'),
          controller: _name,
          maxLength: 80,
          errorText: error(_name.text.trim().isEmpty, 'profile.nameError'),
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
        ),
        AppField(
          label: t('field.trade'),
          errorText: error(!_hasTrade, 'profile.tradeError'),
          child: TradeChips(
            form: _form,
            onChanged: (form) => setState(() => _form = form),
          ),
        ),
        AppField(
          label: t('masterForm.experience'),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final experience in Experience.values)
                AppChip(
                  label: experience.range ?? t(experience.labelKey!),
                  selected: _form.experience == experience,
                  onTap: () => setState(
                    () => _form = _form.copyWith(experience: experience),
                  ),
                ),
            ],
          ),
        ),
        AppTextField(
          label: t('field.district'),
          controller: _districts,
          errorText: error(
            _districts.text.trim().isEmpty,
            'profile.districtError',
          ),
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
        ),
        AppTextField(
          label: t('profile.about'),
          controller: _about,
          maxLines: 4,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }
}

/// Работа мастера: название, коллекция, срок, цена и что сделано.
class WorkEditForm extends StatefulWidget {
  const WorkEditForm(this.work, {super.key});

  final Work work;

  @override
  State<WorkEditForm> createState() => _WorkEditFormState();
}

class _WorkEditFormState extends State<WorkEditForm> {
  late final _title = TextEditingController(text: widget.work.title);
  late final _category = TextEditingController(text: widget.work.category);
  late final _done = TextEditingController(text: widget.work.done.join('\n'));
  late int? _hours = widget.work.term.inHours;
  late int? _price = widget.work.price;
  bool _showErrors = false;

  @override
  void dispose() {
    _title.dispose();
    _category.dispose();
    _done.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String? error(bool wrong, String key) =>
        _showErrors && wrong ? t(key) : null;
    final isTermBad = (_hours ?? 0) < 1 || _hours! > 24 * 999;
    return ReasonForm(
      button: t('common.save'),
      check: () {
        setState(() => _showErrors = true);
        return _title.text.trim().isNotEmpty &&
            _category.text.trim().isNotEmpty &&
            !isTermBad &&
            (_price ?? 0) > 0;
      },
      send: (reason) async {
        await editWork(
          widget.work.id!,
          title: _title.text.trim(),
          category: _category.text.trim(),
          termHours: _hours!,
          price: _price!,
          done: [
            for (final line in _done.text.split('\n'))
              if (line.trim().isNotEmpty) line.trim(),
          ],
          reason: reason,
        );
        return t('staff.done');
      },
      children: [
        AppTextField(
          label: t('field.title'),
          controller: _title,
          maxLength: 60,
          errorText: error(_title.text.trim().isEmpty, 'newWork.titleError'),
          onChanged: (_) => setState(() {}),
        ),
        AppTextField(
          label: t('field.collection'),
          controller: _category,
          maxLength: 30,
          errorText: error(
            _category.text.trim().isEmpty,
            'newWork.collectionError',
          ),
          onChanged: (_) => setState(() {}),
        ),
        AppAmountField(
          label: t('staff.work.hours'),
          value: _hours,
          errorText: error(isTermBad, 'newWork.termError'),
          onChanged: (value) => setState(() => _hours = value),
        ),
        AppAmountField(
          label: t('field.cost'),
          value: _price,
          errorText: error((_price ?? 0) == 0, 'newWork.costError'),
          onChanged: (value) => setState(() => _price = value),
        ),
        AppTextField(
          label: t('work.done'),
          hint: t('newWork.doneHint'),
          controller: _done,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }
}
