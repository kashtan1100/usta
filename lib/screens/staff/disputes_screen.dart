import 'package:flutter/material.dart';

import '../../data/staff/staff_bookings.dart';
import '../../l10n/translations.dart';
import '../../models/staff/staff_booking.dart';
import '../../ui_kit/ui_kit.dart';
import 'booking_view.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';

/// Споры о неявке и проблемы с работой: очередь и решённые. Решают их
/// в самом заказе: там видно всё, что случилось.
class DisputesScreen extends StatefulWidget {
  const DisputesScreen({super.key, required this.isWork});

  /// Какую вкладку открыть первой.
  final bool isWork;

  @override
  State<DisputesScreen> createState() => _DisputesScreenState();
}

class _DisputesScreenState extends State<DisputesScreen> {
  late bool _isWork = widget.isWork;
  bool _isOpen = true;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return StaffSplit(
      title: t('staff.disputes'),
      detail: StaffBookingView.new,
      screen: StaffBookingScreen.new,
      list: (selected, onOpen) => [
        AppSegmented(
          labels: [t('staff.issue.noShow'), t('staff.issue.workProblem')],
          selected: _isWork ? 1 : 0,
          onChanged: (index) => setState(() => _isWork = index == 1),
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final isOpen in const [true, false])
              AppChip(
                label: t(
                  isOpen ? 'staff.disputesOpen' : 'staff.disputesClosed',
                ),
                selected: isOpen == _isOpen,
                onTap: () => setState(() => _isOpen = isOpen),
              ),
          ],
        ),
        StaffList<DisputeRow>(
          key: ValueKey((_isWork, _isOpen)),
          load: (before) =>
              loadDisputes(before, isWork: _isWork, isOpen: _isOpen),
          empty: t('staff.disputesEmpty'),
          itemBuilder: (row) => DisputeRowCard(
            row,
            selected: row.bookingId == selected,
            onTap: () => onOpen(row.bookingId),
          ),
        ),
      ],
    );
  }
}
