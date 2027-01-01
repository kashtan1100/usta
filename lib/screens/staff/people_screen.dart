import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/staff/staff_people.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/staff/person.dart';
import '../../ui_kit/ui_kit.dart';
import 'person_view.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';

/// Люди: поиск по имени, номеру в базе или телефону целиком. По части
/// телефона сервер не ищет.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, this.filter = PeopleFilter.all});

  final PeopleFilter filter;

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  late PeopleFilter _filter = widget.filter;
  String _query = '';
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _search(String text) {
    _typing?.cancel();
    _typing = Timer(
      const Duration(milliseconds: 400),
      () => setState(() => _query = text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return StaffSplit(
      title: t('staff.people.title'),
      detail: StaffPersonView.new,
      screen: StaffPersonScreen.new,
      list: (selected, onOpen) => [
        AppSearchField(hint: t('staff.people.search'), onChanged: _search),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final filter in PeopleFilter.values)
              AppChip(
                label: t(filter.labelKey),
                selected: filter == _filter,
                onTap: () => setState(() => _filter = filter),
              ),
          ],
        ),
        StaffList<PersonRow>(
          key: ValueKey((_query, _filter)),
          load: (before) => loadPeople(before, query: _query, filter: _filter),
          icon: AppIcons.profile,
          empty: t('staff.people.empty'),
          emptyHint: t('staff.emptyHint'),
          itemBuilder: (person) => PersonRowCard(
            person: person,
            selected: person.id == selected,
            subtitle: [
              '№${person.id}',
              if (person.staff case final role?) t(role.labelKey),
              if (person.masterName case final name?
                  when name != person.name) ...[
                t('booking.master'),
                name,
              ] else
                t(
                  person.masterName == null
                      ? 'booking.client'
                      : 'booking.master',
                ),
              t.staffDay(person.createdAt),
            ].join(', '),
            onTap: () => onOpen(person.id),
          ),
        ),
      ],
    );
  }
}
