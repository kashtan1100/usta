import 'package:flutter/material.dart';

import '../../data/staff/staff_team.dart';
import '../../l10n/translations.dart';
import '../../models/staff/log_entry.dart';
import '../../models/staff/staff_role.dart';
import '../../ui_kit/ui_kit.dart';
import 'booking_view.dart';
import 'person_view.dart';
import 'staff_gate.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';

/// Журнал: всё, что делали сотрудники. Модератор видит только своё.
class StaffLogScreen extends StatefulWidget {
  const StaffLogScreen({super.key, this.member});

  /// Только этого сотрудника. null: всех, кого можно.
  final StaffMember? member;

  @override
  State<StaffLogScreen> createState() => _StaffLogScreenState();
}

class _StaffLogScreenState extends State<StaffLogScreen> {
  late StaffMember? _member = widget.member;

  /// Одно действие. null: все.
  String? _action;

  /// Что ищут чаще всего. Остальное видно в общем списке.
  static const _actions = [
    null,
    'payment.refund',
    'booking.resolveNoShow',
    'booking.resolveWork',
    'booking.cancel',
    'user.block',
    'user.contacts',
    'booking.messages',
    'team.set',
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String label(String? action) => action == null
        ? t('common.all')
        : t('staff.log.${action.replaceAll('.', '_')}');
    return StaffGate(
      child: AppPage(
        title: t('staff.log.title'),
        gap: AppSpacing.xl,
        children: [
          if (_member case final member?)
            Align(
              alignment: Alignment.centerLeft,
              child: AppFilterChip(
                label: member.name,
                onRemove: () => setState(() => _member = null),
              ),
            ),
          AppSelectField(
            label: t('staff.log.filter'),
            value: label(_action),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final action in _actions)
                  AppChip(
                    label: label(action),
                    selected: action == _action,
                    onTap: () => setState(() => _action = action),
                  ),
              ],
            ),
          ),
          StaffList<LogEntry>(
            key: ValueKey((_member?.id, _action)),
            load: (before) =>
                loadStaffLog(before, staffId: _member?.id, action: _action),
            icon: AppIcons.journal,
            empty: t('staff.log.empty'),
            itemBuilder: _entry,
          ),
        ],
      ),
    );
  }

  Widget _entry(LogEntry entry) {
    final t = context.t;
    final booking = entry.bookingId;
    final user = entry.userId;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xxs,
        children: [
          LogEntryView(entry),
          if (booking != null || user != null)
            Wrap(
              spacing: AppSpacing.page,
              children: [
                if (booking != null)
                  AppLinkButton(
                    label: t('staff.bookingTitle', {'id': '$booking'}),
                    onTap: () =>
                        openScreen(context, StaffBookingScreen(booking)),
                  ),
                if (user != null)
                  AppLinkButton(
                    label: t('staff.personTitle', {'id': '$user'}),
                    onTap: () => openScreen(context, StaffPersonScreen(user)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
