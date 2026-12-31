/// Положения ползунка в километрах, от [min] до [max]. Внизу мельче: между
/// 2 и 2,5 км разница есть, а между 60 и 61 нет.
List<double> kmSteps(double min, double max) => [
  for (
    var km = min;
    km < max;
    km += km < 10
        ? 0.5
        : km < 30
        ? 1
        : 5
  )
    km,
  max,
];

/// Номер ближайшего положения.
int nearestStep(List<double> steps, double km) {
  var best = 0;
  for (var i = 1; i < steps.length; i++) {
    if ((steps[i] - km).abs() < (steps[best] - km).abs()) best = i;
  }
  return best;
}
