import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../models/master.dart';
import 'not_loaded.dart';

/// Мастера с сервера. Сам показывает «загружаем» и «нет связи, повторить»,
/// [builder] вызывается, только когда список уже есть.
class CatalogView extends StatelessWidget {
  const CatalogView({super.key, required this.builder});

  final Widget Function(BuildContext context, List<Master> masters) builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: catalog,
    builder: (context, _) {
      if (catalog.masters != null) return builder(context, catalogMasters);
      return NotLoaded(error: catalog.error, onRetry: catalog.load);
    },
  );
}
