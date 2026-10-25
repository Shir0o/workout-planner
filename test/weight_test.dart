import 'package:flutter_test/flutter_test.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/domain/weight.dart';

void main() {
  test('display leaves kg alone and converts lb once', () {
    expect(weightForDisplay(100, WeightUnit.kg), 100);
    expect(weightForDisplay(100, WeightUnit.lb), closeTo(220.462, 0.001));
  });

  test('input converts lb back to kg', () {
    expect(weightToKg(100, WeightUnit.kg), 100);
    expect(weightToKg(220.462, WeightUnit.lb), closeTo(100, 0.001));
  });

  test('a display round trip keeps the stored value', () {
    final shown = weightForDisplay(102.5, WeightUnit.lb);
    expect(weightToKg(shown, WeightUnit.lb), closeTo(102.5, 0.0001));
  });

  test('weight labels drop a trailing zero', () {
    expect(formatWeight(100), '100');
    expect(formatWeight(220.5), '220.5');
  });
}
