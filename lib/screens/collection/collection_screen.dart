import 'package:flutter/material.dart';

import '../../data/catalog.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/request_button.dart';
import '../../widgets/works_grid.dart';
import '../work/work_screen.dart';

/// Открывает коллекцию мастера. Работа в ней одна: сразу её.
Future<void> openCollection(
  BuildContext context,
  Master master,
  WorkCollection collection,
) => openScreen(context, switch (collection.worksOf(master)) {
  [final work] => WorkScreen(master: master, work: work),
  _ => CollectionScreen(master: master, collection: collection),
});

/// Все работы одной коллекции. Макета нет.
class CollectionScreen extends StatelessWidget {
  const CollectionScreen({
    super.key,
    required this.master,
    required this.collection,
  });

  final Master master;
  final WorkCollection collection;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: catalog,
    builder: (context, _) {
      final t = context.t;
      final master = currentMaster(this.master);
      final works = collection.worksOf(master);
      return AppPage(
        title: collection.title,
        maxWidth: AppWidth.page,
        bottom: RequestButton(master: master, label: t('master.request')),
        children: [
          Text(
            '${master.name}, ${t('common.works', {'count': works.length})}',
            style: context.text.body,
          ),
          WorksGrid(master: master, works: works),
        ],
      );
    },
  );
}
