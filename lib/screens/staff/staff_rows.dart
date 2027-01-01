import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/staff/log_entry.dart';
import '../../models/staff/person.dart';
import '../../models/staff/staff_booking.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';

/// Строки списков панели.

/// Заказ: номер, задача, кто с кем, когда и что с ним не так.
class BookingRowCard extends StatelessWidget {
  const BookingRowCard(
    this.row, {
    super.key,
    this.selected = false,
    required this.onTap,
  });

  final StaffBookingRow row;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppCard(
      selected: selected,
      onTap: row.isOwn ? null : onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xxs,
        children: [
          CardTitle(
            '№${row.id}',
            label: t.bookingState(row.status),
            tone: row.status.tone,
          ),
          Text(
            row.isOwn ? t('staff.ownBooking') : row.task,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.body,
          ),
          Text(
            '${t.personName(row.client)} → ${t.personName(row.master)}',
            style: context.text.caption,
          ),
          Text(t.staffTime(row.startsAt), style: context.text.caption),
          if (row.issues.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final issue in row.issues)
                    AppStatusLabel(t(issue.labelKey), tone: AppStatusTone.bad),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Спор или проблема: сколько денег ждёт и что написали.
class DisputeRowCard extends StatelessWidget {
  const DisputeRowCard(
    this.row, {
    super.key,
    this.selected = false,
    required this.onTap,
  });

  final DisputeRow row;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final winner = row.winner;
    return AppCard(
      selected: selected,
      onTap: row.isOwn ? null : onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xxs,
        children: [
          CardTitle(
            '№${row.bookingId}',
            label: winner == null
                ? row.amount == 0
                      ? t('staff.noMoney')
                      : t.sum(row.amount)
                : t(winner.labelKey),
            tone: winner == null
                ? AppStatusTone.waiting
                : AppStatusTone.neutral,
          ),
          Text(
            row.isOwn ? t('staff.ownBooking') : row.task,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.body,
          ),
          Text(
            '${t.personName(row.client)} → ${t.personName(row.master)}',
            style: context.text.caption,
          ),
          if (row.reason.isNotEmpty)
            Text(
              '«${row.reason}»',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption,
            ),
          Text(
            '${t(row.openedBy.labelKey)}, ${t.staffTime(row.at)}',
            style: context.text.caption,
          ),
        ],
      ),
    );
  }
}

/// Человек: имя, номер в базе, роль и метка блокировки.
class PersonRowCard extends StatelessWidget {
  const PersonRowCard({
    super.key,
    required this.person,
    this.subtitle,
    this.selected = false,
    this.onTap,
  });

  final PersonRef person;

  /// null: номер в базе.
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final name = t.personName(person);
    return AppCard(
      selected: selected,
      onTap: onTap,
      child: AppListRow(
        leading: MasterAvatar.person(
          id: person.id,
          name: name,
          avatar: person.avatar,
          size: 44,
        ),
        title: name,
        subtitle: [
          subtitle ?? '№${person.id}',
          if (person.isBlocked) t('staff.people.isBlocked'),
        ].join(', '),
        trailing: onTap == null ? null : const AppNextArrow(),
      ),
    );
  }
}

/// Заголовок карточки и метка справа. На узком месте метка уходит вниз.
class CardTitle extends StatelessWidget {
  const CardTitle(this.title, {super.key, this.label, this.tone});

  final String title;
  final String? label;
  final AppStatusTone? tone;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.xxs,
    children: [
      Text(title, style: context.text.name),
      if (label case final label?)
        AppStatusLabel(label, tone: tone ?? AppStatusTone.neutral),
    ],
  );
}

/// Карточка с заголовком: общий вид частей заказа и человека.
class StaffCard extends StatelessWidget {
  const StaffCard({
    super.key,
    required this.title,
    this.label,
    this.tone,
    required this.children,
  });

  final String title;
  final String? label;
  final AppStatusTone? tone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        CardTitle(title, label: label, tone: tone),
        ...children,
      ],
    ),
  );
}

/// Подпись и под ней значение: «Причина» и сам текст.
class LabeledText extends StatelessWidget {
  const LabeledText(this.label, this.text, {super.key});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: context.text.small),
        Text(text, style: context.text.body),
      ],
    ),
  );
}

/// Строки журнала. Показываем последние, остальные по кнопке.
class LogList extends StatefulWidget {
  const LogList(this.entries, {super.key});

  final List<LogEntry> entries;

  @override
  State<LogList> createState() => _LogListState();
}

class _LogListState extends State<LogList> {
  static const _short = 4;
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final entries = widget.entries;
    if (entries.isEmpty) {
      return Text(t('staff.log.empty'), style: context.text.caption);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        for (final entry in _isOpen ? entries : entries.take(_short))
          LogEntryView(entry),
        if (!_isOpen && entries.length > _short)
          Align(
            alignment: Alignment.centerLeft,
            child: AppLinkButton(
              label: t('common.showMore'),
              onTap: () => setState(() => _isOpen = true),
            ),
          ),
      ],
    );
  }
}

/// Одна запись журнала: что, кто, когда, что поменялось и зачем.
class LogEntryView extends StatelessWidget {
  const LogEntryView(this.entry, {super.key});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final by = entry.by;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.logAction(entry), style: context.text.label),
          for (final line in t.logDetails(entry))
            Text(line, style: context.text.body),
          if (entry.reason.isNotEmpty)
            Text('«${entry.reason}»', style: context.text.body),
          Text(
            [
              if (by == null)
                t('staff.log.command')
              else
                t.nameOr(by.name, by.id),
              t.staffTime(entry.at),
            ].join(', '),
            style: context.text.small,
          ),
        ],
      ),
    );
  }
}
