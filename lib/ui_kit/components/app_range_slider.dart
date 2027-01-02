import 'package:flutter/material.dart';

import 'app_slider_row.dart';

/// Ползунок с двумя ручками: от и до. Ручки можно свести вместе, тогда
/// между ними ничего нет.
///
/// Ходит по положениям от 0 до [max], что они значат, говорит [text].
class AppRangeSlider extends StatelessWidget {
  const AppRangeSlider({
    super.key,
    required this.label,
    required this.start,
    required this.end,
    required this.max,
    required this.text,
    required this.onChanged,
  });

  /// Слышно с экранным диктором, на экране подпись ставят рядом.
  final String label;
  final int start;
  final int end;
  final int max;
  final String Function(int value) text;
  final void Function(int start, int end) onChanged;

  @override
  Widget build(BuildContext context) => SliderTheme(
    data: appSliderTheme(context),
    child: Semantics(
      container: true,
      label: label,
      child: RangeSlider(
        values: RangeValues(start.toDouble(), end.toDouble()),
        max: max.toDouble(),
        divisions: max,
        semanticFormatterCallback: (value) => text(value.round()),
        onChanged: (values) =>
            onChanged(values.start.round(), values.end.round()),
      ),
    ),
  );
}
