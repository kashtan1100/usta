import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/staff/staff.dart';
import '../../data/staff/staff_people.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/staff/person.dart';
import '../../ui_kit/ui_kit.dart';
import 'reason_form.dart';
import 'staff_rows.dart';

/// Блокировка: срок, что станет с заказами человека, причина для него
/// и заметка для своих.
class BlockForm extends StatefulWidget {
  const BlockForm(this.person, {super.key});

  final Person person;

  @override
  State<BlockForm> createState() => _BlockFormState();
}

class _BlockFormState extends State<BlockForm> {
  final _note = TextEditingController();

  /// Дней. null: без срока, так может только админ.
  int? _days = 1;
  BlockPlan? _plan;
  String? _planError;

  /// Ответ на прежний срок, который опоздал, не показываем.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// Что станет с заказами при таком сроке.
  Future<void> _load() async {
    if (!mounted) return;
    final request = ++_request;
    final t = context.t;
    setState(() {
      _plan = null;
      _planError = null;
    });
    BlockPlan? plan;
    String? error;
    try {
      plan = await previewBlock(widget.person.id, days: _days);
    } on ApiException catch (failure) {
      error = t.error(failure);
    }
    if (!mounted || request != _request) return;
    setState(() {
      _plan = plan;
      _planError = error;
    });
  }

  void _choose(int? days) {
    setState(() => _days = days);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final plan = _plan;
    final error = _planError;
    final max = staff.me?.limits?.blockDays;
    String term(int? days) =>
        days == null ? t('blocked.forever') : t('common.days', {'count': days});
    final name = t.nameOr(widget.person.name, widget.person.id);
    return ReasonForm(
      reasonLabel: t('staff.block.reasonLabel'),
      reasonHint: t('staff.block.reasonHint'),
      button: t('staff.block.button'),
      isDanger: true,
      // Последствия ещё не видны: решать рано.
      check: () => plan != null,
      confirm: () => (
        title: t('staff.block.confirm', {'name': name}),
        text: [
          t('staff.block.confirmText', {'term': term(_days)}),
          if (plan!.cancelled.isNotEmpty)
            t('staff.block.confirmCancel', {'count': plan.cancelled.length}),
          if (plan.frozen.isNotEmpty)
            t('staff.block.confirmFreeze', {'count': plan.frozen.length}),
        ].join(' '),
      ),
      send: (reason) async {
        await blockPerson(
          widget.person.id,
          days: _days,
          reason: reason,
          note: _note.text.trim(),
        );
        return t('staff.block.done');
      },
      onRefused: (_) => _load(),
      children: [
        AppField(
          label: t('staff.block.term'),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final days in const [1, 3, 7, 30, null])
                if (max == null || days != null && days <= max)
                  AppChip(
                    label: term(days),
                    selected: days == _days,
                    onTap: () => _choose(days),
                  ),
            ],
          ),
        ),
        if (error != null) ...[
          AppErrorText(error),
          Align(
            alignment: Alignment.centerLeft,
            child: AppLinkButton(label: t('common.retry'), onTap: _load),
          ),
        ] else if (plan == null)
          AppLoading(label: t('staff.block.counting'))
        else
          _Plan(plan),
        AppTextField(
          label: t('staff.block.noteLabel'),
          hint: t('staff.block.noteHint'),
          controller: _note,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }
}

/// Последствия по группам, у каждой свои заказы.
class _Plan extends StatelessWidget {
  const _Plan(this.plan);

  final BlockPlan plan;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return StaffCard(
      title: t('staff.block.effect'),
      children: [
        if (plan.isEmpty)
          Text(t('staff.block.noBookings'), style: context.text.body),
        for (final (key, items) in [
          ('cancelled', plan.cancelled),
          ('frozen', plan.frozen),
          ('needHands', plan.needHands),
          ('kept', plan.kept),
        ])
          if (items.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xxs,
              children: [
                Text(
                  '${t('staff.block.$key')}: ${items.length}',
                  style: context.text.label,
                ),
                for (final item in items)
                  Text(_line(t, item), style: context.text.caption),
              ],
            ),
      ],
    );
  }

  String _line(Translations t, BlockPlanItem item) => [
    '№${item.id} ${item.task}',
    t.staffTime(item.startsAt),
    if (item.travel > 0) '${t('travel.title')} ${t.sum(item.travel)}',
    if (item.work > 0) '${t('money.labor')} ${t.sum(item.work)}',
  ].join(', ');
}
