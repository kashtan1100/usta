import 'package:flutter/material.dart';

import '../../data/staff/staff_team.dart';
import '../../l10n/translations.dart';
import '../../models/staff/staff_role.dart';
import '../../ui_kit/ui_kit.dart';
import 'reason_form.dart';

/// Назначить сотрудником или поменять ему роль и имя. Только для админа.
class TeamForm extends StatefulWidget {
  const TeamForm({
    super.key,
    required this.userId,
    required this.name,
    this.role,
  });

  final int userId;
  final String name;

  /// null: ещё не сотрудник.
  final StaffRole? role;

  @override
  State<TeamForm> createState() => _TeamFormState();
}

class _TeamFormState extends State<TeamForm> {
  late final _name = TextEditingController(text: widget.name);
  late StaffRole _role = widget.role ?? StaffRole.moderator;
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
      // Админу можно всё: переспрашиваем.
      confirm: _role == StaffRole.admin && widget.role != StaffRole.admin
          ? () => (
              title: t('staff.team.confirm'),
              text: t('staff.team.confirmText'),
            )
          : null,
      send: (reason) async {
        await setStaffMember(
          widget.userId,
          role: _role,
          name: _name.text.trim(),
          reason: reason,
        );
        return t('staff.done');
      },
      children: [
        for (final role in StaffRole.values)
          AppOptionRow(
            title: t(role.labelKey),
            subtitle: t('${role.labelKey}Hint'),
            selected: role == _role,
            inCard: false,
            onTap: () => setState(() => _role = role),
          ),
        AppTextField(
          label: t('staff.team.name'),
          hint: t('staff.team.nameHint'),
          controller: _name,
          maxLength: 40,
          errorText: _showError ? t('profile.nameError') : null,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() => _showError = false),
        ),
      ],
    );
  }
}
