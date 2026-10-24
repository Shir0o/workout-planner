import 'models/models.dart';

/// Stored weights are always kg. Convert only when reading input or drawing UI.
double weightForDisplay(double kg, WeightUnit unit) {
  return unit == WeightUnit.kg ? kg : WeightUnit.kg.toLb(kg);
}

double weightToKg(double value, WeightUnit unit) {
  return unit == WeightUnit.kg ? value : WeightUnit.lb.toKg(value);
}

String formatWeight(double value) {
  return value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(1);
}
