import 'package:flutter/material.dart';

import '../../data/staff/staff_support.dart';
import '../../l10n/formats.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/support_labels.dart';
import '../../l10n/translations.dart';
import '../../models/schedule.dart';
import '../../models/staff/staff_ticket.dart';
import '../../ui_kit/ui_kit.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';
import 'ticket_view.dart';

/// Обращения: новые, мои, чужие и закрытые. Справа или отдельным экраном
/// открывается переписка.
class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key});

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  TicketList _list = TicketList.fresh;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return StaffSplit(
      title: t('support.title'),
      detail: TicketView.new,
      screen: StaffTicketScreen.new,
      list: (selected, onOpen) => [
        ListenableBuilder(
          listenable: staffSupport,
          builder: (context, _) => Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final list in TicketList.values)
                AppChip(
                  label: _label(t, list),
                  selected: list == _list,
                  onTap: () => setState(() => _list = list),
                ),
            ],
          ),
        ),
        StaffList<StaffTicket>(
          key: ValueKey(_list),
          every: const Duration(seconds: 5),
          load: (before) => staffSupport.loadPage(before, _list),
          icon: AppIcons.support,
          empty: t('staff.tickets.empty'),
          itemBuilder: (ticket) => ListenableBuilder(
            listenable: staffSupport,
            builder: (context, _) => _TicketCard(
              ticket,
              selected: ticket.info.id == selected,
              onTap: () => onOpen(ticket.info.id),
            ),
          ),
        ),
      ],
    );
  }

  String _label(Translations t, TicketList list) {
    final counts = staffSupport.counts;
    final count = switch (list) {
      TicketList.fresh => counts?.fresh,
      TicketList.mine => counts?.mine,
      _ => null,
    };
    return [
      t(list.labelKey),
      if (count != null && count > 0) '$count',
    ].join(', ');
  }
}

/// Обращение в списке: кто, о чём, последнее сообщение и давно ли ждёт.
class _TicketCard extends StatelessWidget {
  const _TicketCard(this.ticket, {required this.selected, required this.onTap});

  final StaffTicket ticket;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final info = ticket.info;
    final last = ticket.last!;
    final waiting = info.waitingSince;
    return AppCard(
      selected: selected,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xxs,
        children: [
          CardTitle(
            t.nameOr(info.userName, info.userId),
            label: t.staffTicketState(info),
            tone: info.tone,
          ),
          Text(
            [
              t(info.topic.labelKey),
              if (info.booking case final booking?)
                t.bookingLine(booking.task, booking.startsAt),
            ].join(', '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.caption,
          ),
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Text(
                  [
                    if (last.isInternal) '${t('staff.ticket.noteLabel')}:',
                    last.photo != null || last.bytes != null
                        ? t('common.photo')
                        : last.text,
                  ].join(' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.body,
                ),
              ),
              if (ticket.unread > 0)
                Semantics(
                  label: t('chats.unread', {'count': ticket.unread}),
                  excludeSemantics: true,
                  child: AppCountBadge(ticket.unread),
                ),
            ],
          ),
          Text(
            [
              ?info.assignee?.name,
              if (waiting != null)
                t('staff.ticket.waitsSince', {
                  'time': t.shortDate(
                    toTashkent(waiting),
                    now: toTashkent(DateTime.now()),
                  ),
                })
              else
                t.staffTime(last.time),
            ].join(', '),
            style: context.text.small,
          ),
        ],
      ),
    );
  }
}
