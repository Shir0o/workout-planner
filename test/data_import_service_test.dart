import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workout_planner/data/services/data_export_service.dart';
import 'package:workout_planner/data/services/data_import_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';

void main() {
  final plan = SeedData.createGalpinFullBodyPlan();
  final log = WorkoutSessionLog(
    id: 'session-1',
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: DateTime(2026, 10, 22, 7),
    endTime: DateTime(2026, 10, 22, 8),
    durationSeconds: 3600,
    totalVolumeKg: 800,
    totalSets: 1,
    completedSets: [
      CompletedSetLog(
        setId: 'a-sq-0',
        exerciseId: 'a-sq',
        exerciseName: 'Back squat',
        setNumber: 1,
        weight: 100,
        reps: 4,
        unit: WeightUnit.kg,
        completedAt: DateTime(2026, 10, 22, 7, 10),
      ),
    ],
  );

  String backup({List<WorkoutSessionLog>? logs}) {
    return DataExportService.generateJson(
      activePlan: plan,
      otherPlans: const [],
      sessionLogs: logs ?? [log],
      preferredUnit: WeightUnit.lb,
      loggerView: 'focus',
      progressionReminderWeeks: 2,
      coachingTipsEnabled: true,
    );
  }

  test('round-trips an export into plans, logs, and the preferred unit', () {
    final bundle = DataImportService.parse(backup());

    expect(bundle.activePlan.name, 'Full Body 3×');
    expect(bundle.activePlan.workouts, hasLength(3));
    expect(bundle.otherPlans, isEmpty);
    expect(bundle.sessionLogs.single.id, 'session-1');
    expect(bundle.sessionLogs.single.completedSets.single.weight, 100);
    expect(bundle.preferredUnit, WeightUnit.lb);
  });

  test('keeps saved plans as other plans', () {
    final raw = jsonDecode(backup()) as Map<String, dynamic>;
    final active = raw['plans'][0] as Map<String, dynamic>;
    raw['plans'] = [
      active,
      {...active, 'id': 'saved-plan', 'name': 'Saved plan', 'status': 'saved'},
    ];

    final bundle = DataImportService.parse(jsonEncode(raw));

    expect(bundle.activePlan.id, 'galpin-full-body-3x');
    expect(bundle.otherPlans.single.name, 'Saved plan');
  });

  test('drops duplicate session ids and sorts oldest first', () {
    final later = WorkoutSessionLog(
      id: 'session-2',
      workoutKey: 'B',
      workoutTitle: 'Workout B',
      startTime: DateTime(2026, 10, 24, 7),
      endTime: DateTime(2026, 10, 24, 8),
      durationSeconds: 3600,
      totalVolumeKg: 500,
      totalSets: 1,
      completedSets: const [],
    );
    final bundle = DataImportService.parse(backup(logs: [later, log, log]));

    expect(bundle.sessionLogs.map((l) => l.id), ['session-1', 'session-2']);
  });

  test('rejects text that is not JSON', () {
    expect(
      () => DataImportService.parse('not a backup'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('not a Forma backup'),
        ),
      ),
    );
  });

  test('rejects a backup with no plans', () {
    expect(
      () => DataImportService.parse('{"sessionLogs": []}'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('no plans'),
        ),
      ),
    );
  });

  test('rejects a malformed session and names its position', () {
    expect(
      () => DataImportService.parse(
        '{"plans":[${jsonEncode(plan.toJson())}],"sessionLogs":[{"id":"x"}]}',
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Session log 1'),
        ),
      ),
    );
  });
}
