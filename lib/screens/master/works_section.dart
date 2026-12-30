import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';

/// «Все работы» с фильтром по категориям.
class WorksSection extends StatefulWidget {
  const WorksSection({super.key, required this.works});

  final List<Work> works;

  @override
  State<WorksSection> createState() => _WorksSectionState();
}

class _WorksSectionState extends State<WorksSection> {
  /// null значит «Новые»: все работы, сначала новые.
  String? _category;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final categories = {for (final work in widget.works) work.category};
    final works = widget.works.where(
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
            children: [for (final work in works) _WorkCard(work: work)],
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

class _WorkCard extends StatelessWidget {
  const _WorkCard({required this.work});

  final Work work;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final price = t('common.price', {'price': t.amount(work.price)});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppImage(work.image, height: 176),
        const SizedBox(height: AppSpacing.sm),
        Text(work.title, style: AppText.label),
        Text('${t.term(work.term)}, $price', style: AppText.caption),
      ],
    );
  }
}
