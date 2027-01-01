import 'package:flutter/material.dart';

import '../l10n/booking_labels.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Одно время из нескольких: день, часы и пояснение [note]. Занятое красное.
/// Без [onTap] его только видно.
class TimeOptionRow extends StatelessWidget {
  const TimeOptionRow({
    super.key,
    required this.starts,
    required this.ends,
    this.isFree = true,
    this.selected = false,
    this.note,
    this.inCard = true,
    this.onTap,
  });

  final DateTime starts;
  final DateTime ends;
  final bool isFree;
  final bool selected;
  final String? note;

  /// См. [AppOptionRow.inCard].
  final bool inCard;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AppOptionRow(
    title: context.t.timeRange(starts, ends),
    subtitle: isFree ? note : context.t('common.busy'),
    busy: !isFree,
    selected: selected,
    inCard: inCard,
    onTap: onTap,
  );
}
