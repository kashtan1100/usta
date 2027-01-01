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
  final String? note;

  /// Ряд лежит на белой карточке. false: прямо на фоне, в нижнем листе.
  final bool inCard;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final colors = context.colors;
    final note = this.note;
    final ink = isFree ? colors.ink : colors.onBusy;
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: Material(
        color: !isFree
            ? colors.busy
            : selected
            ? colors.primarySoft
            : inCard
            ? colors.background
            : colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: BorderSide(
            width: 2,
            color: selected ? colors.primary : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.control),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.timeRange(starts, ends),
                        style: context.text.label.copyWith(color: ink),
                      ),
                      if (!isFree)
                        Text(
                          t('common.busy'),
                          style: context.text.caption.copyWith(color: ink),
                        )
                      else if (note != null)
                        Text(
                          note,
                          style: context.text.caption.copyWith(
                            color: selected ? colors.ink : null,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onTap != null) _mark(colors),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Кружок справа: видно, что вариант выбирают, и какой выбран.
  Widget _mark(AppColors colors) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: selected ? colors.primary : colors.surface,
      border: Border.all(
        width: 2,
        color: selected ? colors.primary : colors.switchOff,
      ),
      shape: BoxShape.circle,
    ),
    child: selected
        ? AppIcon(AppIcons.check, size: 14, color: colors.onPrimary)
        : null,
  );
}
