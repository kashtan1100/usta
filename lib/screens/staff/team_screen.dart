import 'package:flutter/material.dart';

import '../../data/session.dart';
import '../../data/staff/staff.dart';
import '../../data/staff/staff_people.dart';
import '../../data/staff/staff_team.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/staff/staff_role.dart';
import '../../ui_kit/ui_kit.dart';
import 'log_screen.dart';
import 'people_screen.dart';
import 'reason_form.dart';
import 'staff_gate.dart';
import 'staff_layout.dart';
import 'team_form.dart';

/// Сотрудники: кто работает, роль, имя и снятие. Только для админа.
class TeamScreen extends StatelessWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return StaffGate(
      child: ListenableBuilder(
        listenable: staff,
        builder: (context, _) => AppPage(
          title: t('staff.team.title'),
          gap: AppSpacing.xl,
          children: [
            // Был админом, стал модератором, пока экран открыт.
            if (!staff.isAdmin)
              AppEmpty(
                icon: AppIcons.shield,
                title: t('error.adminOnly'),
                hint: '',
              )
            else ...[
              Text(t('staff.team.about'), style: context.text.body),
              StaffList<StaffMember>(
                load: (_) async => (items: await loadTeam(), next: null),
                empty: t('staff.people.empty'),
                itemBuilder: (member) => _Member(member),
              ),
              AppButton(
                label: t('staff.team.add'),
                onPressed: () => openScreen(
                  context,
                  const PeopleScreen(filter: PeopleFilter.all),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Member extends StatelessWidget {
  const _Member(this.member);

  final StaffMember member;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final isMe = member.id == session.account?.id;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          AppListRow(
            title: isMe ? '${member.name} (${t('review.you')})' : member.name,
            subtitle: [
              t(member.role.labelKey),
              '№${member.id}',
              if (member.since case final since?)
                t('staff.people.since', {'date': t.staffDay(since)}),
            ].join(', '),
          ),
          Wrap(
            spacing: AppSpacing.page,
            children: [
              AppLinkButton(
                label: t('staff.team.change'),
                onTap: () => showAppFormSheet(
                  context,
                  title: t('staff.team.change'),
                  builder: (_) => TeamForm(
                    userId: member.id,
                    name: member.name,
                    role: member.role,
                  ),
                ),
              ),
              AppLinkButton(
                label: t('staff.log.title'),
                onTap: () =>
                    openScreen(context, StaffLogScreen(member: member)),
              ),
              AppLinkButton(
                label: t('staff.team.remove'),
                onTap: () => showAppFormSheet(
                  context,
                  title: t('staff.team.remove'),
                  builder: (_) => ReasonForm(
                    about: t('staff.team.removeAbout'),
                    button: t('staff.team.remove'),
                    isDanger: true,
                    confirm: () => (
                      title: t('staff.team.removeConfirm', {
                        'name': member.name,
                      }),
                      text: t('staff.team.removeAbout'),
                    ),
                    send: (reason) async {
                      await removeStaffMember(member.id, reason);
                      return t('staff.done');
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
