import 'package:flutter/material.dart';

import '../models/master.dart';
import '../models/work.dart';
import '../screens/work/work_screen.dart';
import '../ui_kit/ui_kit.dart';
import 'work_card.dart';

/// Работы мастера плитками, каждая открывается.
class WorksGrid extends StatelessWidget {
  const WorksGrid({super.key, required this.master, required this.works});

  final Master master;
  final Iterable<Work> works;

  @override
  Widget build(BuildContext context) => AppGrid(
    minItemWidth: 160,
    minColumns: 2,
    rowGap: AppSpacing.xl,
    children: [
      for (final work in works)
        WorkCard(
          work: work,
          onTap: () =>
              openScreen(context, WorkScreen(master: master, work: work)),
        ),
    ],
  );
}
