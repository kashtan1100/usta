import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/work_card.dart';
import '../work/work_screen.dart';

/// «Все работы» с фильтром по категориям.
class WorksSection extends StatefulWidget {
  const WorksSection({super.key, required this.master});

  final Master master;

  @override
  State<WorksSection> createState() => _WorksSectionState();
}

class _WorksSectionState extends State<WorksSection> {
  /// null значит «Новые»: все работы, сначала новые.
  String? _category;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final categories = {for (final work in widget.master.works) work.category};
    final works = widget.master.works.where(
      (work) => _category == null || work.category == _category,
    );

    return AppSection(
      title: t('master.allWorks'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          AppChipRow(
            children: [
              _chip(t('master.newest'), null),
              for (final category in categories) _chip(category, category),
            ],
          ),
          AppGrid(
            minItemWidth: 160,
            minColumns: 2,
            rowGap: AppSpacing.xl,
            children: [
              for (final work in works)
                WorkCard(
                  work: work,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          WorkScreen(master: widget.master, work: work),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String? category) => AppChip(
    label: label,
    selected: category == _category,
    onTap: () => setState(() => _category = category),
  );
}
