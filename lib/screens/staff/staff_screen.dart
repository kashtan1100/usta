import 'package:flutter/material.dart';

import '../../data/staff/staff.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/staff/staff_booking.dart';
import '../../models/staff/staff_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../../data/staff/staff_people.dart';
import 'bookings_screen.dart';
import 'disputes_screen.dart';
import 'log_screen.dart';
import 'people_screen.dart';
import 'staff_gate.dart';
import 'team_screen.dart';
import 'tickets_screen.dart';

/// Панель админа: что ждёт сотрудника, сколько ему ещё можно и разделы.
/// Макета нет. Открывать, только если `session.account.staff` не null.
class StaffHomeScreen extends StatefulWidget {
  const StaffHomeScreen({super.key});

  @override
  State<StaffHomeScreen> createState() => _StaffHomeScreenState();
}

class _StaffHomeScreenState extends State<StaffHomeScreen> {
  @override
  void initState() {
    super.initState();
    // Не сразу: пока экран строится, сообщать об изменениях нельзя.
    WidgetsBinding.instance.addPostFrameCallback((_) => staff.open());
  }

  @override
  Widget build(BuildContext context) => StaffGate(
    child: ListenableBuilder(
      listenable: staff,
      builder: (context, _) {
        final t = context.t;
        final me = staff.me;
        final summary = staff.summary;
        final error = staff.error;
        return AppPage(
          title: t('staff.title'),
          maxWidth: AppWidth.page,
          children: [
            if (me == null || summary == null)
              error == null
                  ? AppLoading(label: t('common.loading'))
                  : AppEmpty(
                      icon: AppIcons.offline,
                      title: t.error(error),
                      hint: t('error.retryHint'),
                      action: AppButton(
                        label: t('common.retry'),
                        onPressed: staff.load,
                      ),
                    )
            else ...[
              if (error != null) AppErrorText(t.error(error)),
              Text(
                '${me.name}. ${t(me.role.labelKey)}',
                style: context.text.lead,
              ),
              AppSection(
                title: t('staff.waiting'),
                child: _grid(_waiting(t, summary)),
              ),
              if (me.limits case final limits?) _Limits(limits),
              AppSection(
                title: t('staff.sections'),
                child: _grid(_sections(t)),
              ),
            ],
          ],
        );
      },
    ),
  );

  Widget _grid(List<Widget> children) =>
      AppGrid(minItemWidth: 300, children: children);

  Widget _link(
    AppIcons icon,
    String title,
    String hint,
    Widget screen, {
    int count = 0,
    bool isUrgent = false,
  }) => AppLinkCard(
    icon: icon,
    title: title,
    hint: hint,
    count: count,
    selected: isUrgent && count > 0,
    onTap: () => openScreen(context, screen),
  );

  /// Каждое число ведёт в свой список.
  List<Widget> _waiting(Translations t, StaffSummary summary) => [
    _link(
      AppIcons.support,
      t('staff.newTickets'),
      summary.myUnread > 0
          ? t('staff.myUnread', {'count': summary.myUnread})
          : t('staff.newTicketsHint'),
      const TicketsScreen(),
      count: summary.newTickets,
      isUrgent: true,
    ),
    _link(
      AppIcons.warning,
      t('staff.issue.noShow'),
      t('staff.noShowsHint'),
      const DisputesScreen(isWork: false),
      count: summary.noShows,
      isUrgent: true,
    ),
    _link(
      AppIcons.repair,
      t('staff.issue.workProblem'),
      t('staff.workProblemsHint'),
      const DisputesScreen(isWork: true),
      count: summary.workProblems,
      isUrgent: true,
    ),
    _link(
      AppIcons.calendar,
      t('staff.issue.needHands'),
      t('staff.needHandsHint'),
      const StaffBookingsScreen(issue: BookingIssue.needHands),
      count: summary.needHands,
      isUrgent: true,
    ),
    _link(
      AppIcons.wallet,
      t('staff.issue.stuckPayment'),
      t('staff.stuckHint'),
      const StaffBookingsScreen(issue: BookingIssue.stuckPayment),
      count: summary.stuckPayments,
      isUrgent: true,
    ),
    _link(
      AppIcons.profile,
      t('staff.people.blocked'),
      t('staff.blockedHint'),
      const PeopleScreen(filter: PeopleFilter.blocked),
      count: summary.blocked,
    ),
  ];

  List<Widget> _sections(Translations t) => [
    _link(
      AppIcons.calendar,
      t('staff.bookings'),
      t('staff.bookingsHint'),
      const StaffBookingsScreen(),
    ),
    _link(
      AppIcons.profile,
      t('staff.people.title'),
      t('staff.people.hint'),
      const PeopleScreen(),
    ),
    _link(
      AppIcons.journal,
      t('staff.log.title'),
      t(staff.isAdmin ? 'staff.log.hintAdmin' : 'staff.log.hint'),
      const StaffLogScreen(),
    ),
    if (staff.isAdmin)
      _link(
        AppIcons.shield,
        t('staff.team.title'),
        t('staff.team.hint'),
        const TeamScreen(),
      ),
  ];
}

/// Сколько модератору ещё можно сегодня.
class _Limits extends StatelessWidget {
  const _Limits(this.limits);

  final StaffLimits limits;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppSection(
      title: t('staff.limits.title'),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            AppAmountRow(
              label: t('staff.limits.day'),
              hint: t('staff.limits.of', {'max': t.sum(limits.refundDayMax)}),
              value: t.sum(limits.refundDayLeft),
            ),
            AppAmountRow(
              label: t('staff.limits.booking'),
              value: t.sum(limits.refundMax),
            ),
            AppAmountRow(
              label: t('staff.limits.views'),
              hint: t('staff.limits.viewsHint'),
              value: t('staff.limits.viewsOf', {
                'left': limits.viewsLeft,
                'max': limits.viewsPerDay,
              }),
            ),
            AppAmountRow(
              label: t('staff.limits.block'),
              value: t('common.days', {'count': limits.blockDays}),
            ),
          ],
        ),
      ),
    );
  }
}
