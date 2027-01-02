import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';
import 'app_icon.dart';
import 'app_icon_button.dart';

/// Вид ползунка, один на все.
SliderThemeData appSliderTheme(BuildContext context) {
  final colors = context.colors;
  return SliderThemeData(
    trackHeight: 6,
    activeTrackColor: colors.primary,
    inactiveTrackColor: colors.track,
    thumbColor: colors.primary,
    overlayColor: colors.primary.withValues(alpha: 0.15),
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
    rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 12),
    // Отметок много, они слились бы в линию.
    tickMarkShape: SliderTickMarkShape.noTickMark,
    rangeTickMarkShape: const RoundRangeSliderTickMarkShape(tickMarkRadius: 0),
    showValueIndicator: ShowValueIndicator.never,
  );
}

/// Подпись, значение и ползунок с кнопками «меньше» и «больше» по бокам:
/// точное значение проще поставить ими.
///
/// Ползунок ходит по положениям от 0 до [max], что они значат, говорит [text].
class AppSliderRow extends StatelessWidget {
  const AppSliderRow({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.text,
    required this.onChanged,
    this.valueText,
    this.onChangeEnd,
  });

  final String label;
  final int value;
  final int max;
  final String Function(int value) text;

  /// Если на самом деле значение между положениями.
  final String? valueText;
  final ValueChanged<int> onChanged;

  /// Отпустили ползунок или нажали кнопку.
  final VoidCallback? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    Widget step(AppIcons icon, String key, int next) => AppIconButton(
      icon: icon,
      kind: AppIconButtonKind.muted,
      label: '$label: ${t(key)}',
      onPressed: next < 0 || next > max
          ? null
          : () {
              onChanged(next);
              onChangeEnd?.call();
            },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xxs,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: AppSpacing.sm,
          children: [
            Expanded(child: Text(label, style: context.text.label)),
            Text(valueText ?? text(value), style: context.text.stat),
          ],
        ),
        Row(
          children: [
            step(AppIcons.minus, 'common.less', value - 1),
            Expanded(
              child: SliderTheme(
                data: appSliderTheme(context),
                child: MergeSemantics(
                  child: Semantics(
                    label: label,
                    child: Slider(
                      value: value.toDouble(),
                      max: max.toDouble(),
                      divisions: max,
                      semanticFormatterCallback: (value) => text(value.round()),
                      onChanged: (value) => onChanged(value.round()),
                      onChangeEnd: (_) => onChangeEnd?.call(),
                    ),
                  ),
                ),
              ),
            ),
            step(AppIcons.plus, 'common.greater', value + 1),
          ],
        ),
      ],
    );
  }
}
