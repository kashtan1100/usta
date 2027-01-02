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

/// Много времён на выбор: сначала несколько, остальные по кнопке.
class TimeOptions extends StatefulWidget {
  const TimeOptions({
    super.key,
    required this.children,
    required this.selected,
  });

  final List<Widget> children;

  /// Номер выбранного: его видно всегда. -1: не выбрано.
  final int selected;

  @override
  State<TimeOptions> createState() => _TimeOptionsState();
}

class _TimeOptionsState extends State<TimeOptions> {
  static const _few = 5;
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final children = widget.children;
    // Одно лишнее проще показать, чем прятать за кнопкой.
    final isOpen = _isOpen || children.length <= _few + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        for (final (index, child) in children.indexed)
          if (isOpen || index < _few || index == widget.selected) child,
        if (!isOpen)
          Align(
            alignment: Alignment.centerLeft,
            child: AppLinkButton(
              label: context.t('common.showMore'),
              onTap: () => setState(() => _isOpen = true),
            ),
          ),
      ],
    );
  }
}
