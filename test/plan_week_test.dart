import 'package:flutter_test/flutter_test.dart';
import 'package:workout_planner/domain/plan_week.dart';

void main() {
  final start = DateTime(2026, 10, 1, 7);

  test('the first seven days are week 1', () {
    expect(planWeekFor(startedAt: start, now: start, totalWeeks: 12), 1);
    expect(
      planWeekFor(
        startedAt: start,
        now: start.add(const Duration(days: 6, hours: 23)),
        totalWeeks: 12,
      ),
      1,
    );
  });

  test('week two starts on day eight', () {
    expect(
      planWeekFor(
        startedAt: start,
        now: start.add(const Duration(days: 7)),
        totalWeeks: 12,
      ),
      2,
    );
  });

  test('the week stops at the plan length', () {
    expect(
      planWeekFor(
        startedAt: start,
        now: start.add(const Duration(days: 365)),
        totalWeeks: 12,
      ),
      12,
    );
  });

  test('a start date in the future still reports week one', () {
    expect(
      planWeekFor(
        startedAt: start.add(const Duration(days: 2)),
        now: start,
        totalWeeks: 12,
      ),
      1,
    );
  });
}
