import 'package:flutter/widgets.dart';

import '../data/places.dart';
import '../l10n/translations.dart';
import '../screens/place/places_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Для «Выезжает ко мне» нужно место с точкой на карте. Если его нет,
/// предлагает выбрать. false: так и не выбрали.
Future<bool> askPlaceWithPoint(BuildContext context) async {
  bool hasPoint() => places.current?.point != null;
  if (hasPoint()) return true;
  final picked = await openPlaces(context);
  if (hasPoint()) return true;
  if (picked != null && context.mounted) {
    showAppMessage(context, context.t('filters.comesToMeNoPlace'));
  }
  return false;
}
