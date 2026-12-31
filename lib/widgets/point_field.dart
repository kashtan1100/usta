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
    final picked = await Navigator.of(context).push(
      MaterialPageRoute<LatLng>(builder: (_) => PointScreen(initial: point)),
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
              padding: const EdgeInsets.all(14),
              child: AppListRow(
                leading: const AppIcon(AppIcons.pin, color: AppColors.primary),
                title: t(point == null ? 'place.noPoint' : 'place.changePoint'),
                subtitle: hint,
                trailing: point == null
                    ? const AppIcon(
                        AppIcons.next,
                        size: 20,
                        color: AppColors.textSecondary,
                      )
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
