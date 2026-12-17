import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/data/services/data_export_service.dart';
import 'package:workout_planner/data/services/data_import_service.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalStorageService storage;
  late WorkoutViewModel vm;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await openSqliteTestStorage();
    vm = WorkoutViewModel(
      storageService: storage,
      now: () => DateTime(2026, 10, 24),
    );
  });

  tearDown(() => vm.dispose());

  WorkoutSessionLog log() {
    return WorkoutSessionLog(
      id: 'session-import',
      workoutKey: 'A',
      workoutTitle: 'Workout A',
      startTime: DateTime(2026, 10, 20, 7),
      endTime: DateTime(2026, 10, 20, 8),
      durationSeconds: 3600,
      totalVolumeKg: 400,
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
          completedAt: DateTime(2026, 10, 20, 7, 10),
        ),
      ],
    );
  }

  ImportBundle bundle({List<WorkoutSessionLog>? logs}) {
    final plan = SeedData.createGalpinFullBodyPlan().copyWith(
      id: 'imported-plan',
      name: 'Imported plan',
    );
    return DataImportService.parse(
      DataExportService.generateJson(
        activePlan: plan,
        otherPlans: [SeedData.createBlankPlan()],
        sessionLogs: logs ?? [log()],
        preferredUnit: WeightUnit.lb,
        loggerView: 'focus',
        progressionReminderWeeks: 2,
        coachingTipsEnabled: true,
      ),
    );
  }

  test('replaces the plan and persists the imported sessions', () {
    expect(vm.importBundle(bundle()), isTrue);

    expect(vm.currentPlan!.name, 'Imported plan');
    expect(
      vm.otherPlans.map((plan) => plan.name),
      containsAll(['My Plan', 'Full Body 3×']),
    );
    expect(vm.sessionLogs.single.id, 'session-import');
    expect(vm.preferredUnit, WeightUnit.lb);

    expect(storage.getActivePlan()!.name, 'Imported plan');
    expect(storage.getWorkoutSessionLogs().single.id, 'session-import');
    expect(
      storage.getOtherPlans().map((plan) => plan.name),
      containsAll(['My Plan', 'Full Body 3×']),
    );
  });

  test('merges by session id instead of duplicating', () {
    vm.importBundle(bundle());
    vm.importBundle(bundle());

    expect(vm.sessionLogs, hasLength(1));
    expect(storage.getWorkoutSessionLogs(), hasLength(1));
  });

  test('keeps the replaced plan and local archived plans', () {
    final original = vm.currentPlan!;
    vm.setStateForTest(
      otherPlans: [SeedData.createBlankPlan().copyWith(id: 'local-other')],
    );

    vm.importBundle(bundle());

    final ids = vm.otherPlans.map((plan) => plan.id).toSet();
    expect(ids, contains(original.id));
    expect(ids, contains('local-other'));
    expect(vm.currentPlan!.name, 'Imported plan');
    expect(
      storage.getOtherPlans().map((plan) => plan.id),
      contains(original.id),
    );
  });

  test('refuses to import during an active workout', () {
    vm.startWorkout();

    expect(vm.importBundle(bundle()), isFalse);
    expect(vm.currentPlan!.name, isNot('Imported plan'));
    expect(vm.sessionLogs, isEmpty);
  });
}
