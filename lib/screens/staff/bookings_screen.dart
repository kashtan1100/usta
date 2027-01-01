import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/staff/staff_bookings.dart';
import '../../l10n/translations.dart';
import '../../models/staff/staff_booking.dart';
import '../../ui_kit/ui_kit.dart';
import 'booking_view.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';

/// Заказы: поиск по номеру, фильтры по состоянию и по тому, что не так.
class StaffBookingsScreen extends StatefulWidget {
  const StaffBookingsScreen({super.key, this.issue, this.person});

  /// Сразу только с этой бедой: нажали на число в сводке.
  final BookingIssue? issue;

  /// Заказы одного человека.
  final ({int id, String name})? person;

  @override
  State<StaffBookingsScreen> createState() => _StaffBookingsScreenState();
}

class _StaffBookingsScreenState extends State<StaffBookingsScreen> {
  late BookingIssue? _issue = widget.issue;
  late ({int id, String name})? _person = widget.person;
  BookingFilter _filter = BookingFilter.all;
  int? _number;
  bool _isBadNumber = false;
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  /// Ищем по номеру целиком. Ждём, пока его допишут.
  void _search(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 400), () {
      final clean = text.replaceAll(RegExp(r'[№#\s]'), '');
      final number = clean.length < 16 ? int.tryParse(clean) : null;
      setState(() {
        _isBadNumber = clean.isNotEmpty && (number ?? 0) <= 0;
        _number = _isBadNumber ? null : number;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return StaffSplit(
      title: t('staff.bookings'),
      detail: StaffBookingView.new,
      screen: StaffBookingScreen.new,
      list: (selected, onOpen) => [
        AppSearchField(hint: t('staff.bookingsSearch'), onChanged: _search),
        if (_isBadNumber) AppErrorText(t('staff.bookingsSearchError')),
        if (_person case final person?)
          Align(
            alignment: Alignment.centerLeft,
            child: AppFilterChip(
              label: person.name,
              onRemove: () => setState(() => _person = null),
            ),
          ),
        AppSelectField(
          label: t('staff.filterStatus'),
          value: t(_filter.labelKey),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final filter in BookingFilter.values)
                AppChip(
                  label: t(filter.labelKey),
                  selected: filter == _filter,
                  onTap: () => setState(() => _filter = filter),
                ),
            ],
          ),
        ),
        AppSelectField(
          label: t('staff.filterIssue'),
          value: t(_issue?.labelKey ?? 'staff.anyIssue'),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final issue in [null, ...BookingIssue.values])
                AppChip(
                  label: t(issue?.labelKey ?? 'staff.anyIssue'),
                  selected: issue == _issue,
                  onTap: () => setState(() => _issue = issue),
                ),
            ],
          ),
        ),
        StaffList<StaffBookingRow>(
          key: ValueKey((_number, _person?.id, _filter, _issue)),
          load: (before) => loadStaffBookings(
            before,
            number: _number,
            userId: _person?.id,
            filter: _filter,
            issue: _issue,
          ),
          icon: AppIcons.calendar,
          empty: t('staff.bookingsEmpty'),
          emptyHint: t('staff.emptyHint'),
          itemBuilder: (row) => BookingRowCard(
            row,
            selected: row.id == selected,
            onTap: () => onOpen(row.id),
          ),
        ),
      ],
    );
  }
}
