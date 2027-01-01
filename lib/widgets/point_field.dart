import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../l10n/translations.dart';
import '../screens/place/point_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Точка на карте в форме: картинка карты, нажатие открывает [PointScreen].
/// Точка всегда по желанию: карта могла и не загрузиться.
class PointField extends StatelessWidget {
  const PointField({
    super.key,
    required this.label,
    required this.hint,
    required this.point,
    required this.onChanged,
  });

  final String label;

  /// Зачем отмечать.
  final String hint;

  /// null, пока не отметили.
  final LatLng? point;

  /// null: точку убрали.
  final ValueChanged<LatLng?> onChanged;

  Future<void> _pick(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await openScreen<LatLng>(
      context,
      PointScreen(initial: point),
    );
    if (picked != null && context.mounted) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final point = this.point;
    return AppField(
      label: label,
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => _pick(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (point != null)
              SizedBox(
                height: 140,
                child: AppMap(
                  center: point,
                  label: label,
                  zoom: 16,
                  interactive: false,
                  markers: [AppMapMarker.pin(point)],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.card),
              child: AppListRow(
                leading: AppIcon(AppIcons.pin, color: context.colors.primary),
                title: t(point == null ? 'place.noPoint' : 'place.changePoint'),
                subtitle: hint,
                trailing: point == null
                    ? const AppNextArrow()
                    : AppIconButton(
                        icon: AppIcons.close,
                        kind: AppIconButtonKind.muted,
                        label: t('place.removePoint'),
                        onPressed: () => onChanged(null),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
