import '../ui_kit/ui_kit.dart';

/// Профессии. Название берётся из переводов по [labelKey].
enum Trade {
  plumber(AppIcons.plumber),
  electrician(AppIcons.electrician),
  finishing(AppIcons.finishing),
  tiling(AppIcons.tiling),
  furniture(AppIcons.furniture),
  climate(AppIcons.climate),
  welding(AppIcons.welding);

  const Trade(this.icon);

  final AppIcons icon;

  String get labelKey => 'trade.$name';
}
