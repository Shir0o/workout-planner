import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalStorageService storage;
  late WorkoutViewModel vm;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await openSqliteTestStorage();
    vm = WorkoutViewModel(storageService: storage);
    vm.setWeightUnit(WeightUnit.lb);
  });

  tearDown(() => vm.dispose());

  WorkoutSessionLog lbLog() {
    return WorkoutSessionLog(
      id: 'session-lb',
      workoutKey: 'A',
      workoutTitle: 'Workout A',
      startTime: DateTime(2026, 10, 22, 7),
      endTime: DateTime(2026, 10, 22, 8),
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
          unit: WeightUnit.lb,
          completedAt: DateTime(2026, 10, 22, 7, 10),
        ),
      ],
    );
  }

  test('last-session hint converts a stored kg weight once', () async {
    vm.setStateForTest(sessionLogs: [lbLog()]);

    expect(await vm.lastSessionHint('Back squat'), 'last: 220.5×4');
  });

  test('e1RM uses the stored kg weight even when the old unit says lb', () {
    vm.setStateForTest(sessionLogs: [lbLog()]);

    expect(vm.e1rmEntries.single.e1rmKg, closeTo(113.33, 0.01));
  });

  test('finishing a set with an lb unit records kg once', () {
    final plan = vm.currentPlan!;
    final workout = plan.workouts.first;
    final exercise = workout.exercises.first;
    final lbSet = exercise.sets.first.copyWith(unit: WeightUnit.lb);
    final updatedExercise = exercise.copyWith(
      sets: [lbSet, ...exercise.sets.skip(1)],
    );
    final updatedWorkout = workout.copyWith(
      exercises: [updatedExercise, ...workout.exercises.skip(1)],
    );
    vm.completeOnboarding(
      chosenPlan: plan.copyWith(
        workouts: [updatedWorkout, ...plan.workouts.skip(1)],
      ),
    );

    vm.startWorkout();
    vm.updateSetDetails(
      exerciseId: updatedExercise.id,
      setId: lbSet.id,
      weight: 100,
      reps: 4,
      markCompleted: true,
    );
    vm.finishWorkout();

    final log = vm.sessionLogs.single;
    expect(log.completedSets.single.weight, 100);
    expect(log.totalVolumeKg, 400);
  });

  test('editing a legacy lb log keeps its volume in kg', () {
    final log = lbLog();
    final session = PastSession.fromLogs([log]).single;
    final editedSet = session.exercises.single.sets.single.copyWith(
      weight: 100,
      reps: 5,
    );
    final edited = session.copyWith(
      exercises: [
        session.exercises.single.copyWith(sets: [editedSet]),
      ],
    );

    final applied = edited.applyTo(log);

    expect(applied.completedSets.single.weight, 100);
    expect(applied.totalVolumeKg, 500);
  });

  test('switching units refreshes the plan row labels', () {
    vm.setWeightUnit(WeightUnit.kg);
    expect(vm.currentPlan!.workouts.first.exercises.first.meta, contains('kg'));

    vm.setWeightUnit(WeightUnit.lb);
    expect(vm.currentPlan!.workouts.first.exercises.first.meta, contains('lb'));
  });
}
