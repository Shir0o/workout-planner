import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalStorageService storage;
  late DateTime now;
  late WorkoutViewModel vm;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await openSqliteTestStorage();
    now = DateTime(2026, 10, 1, 7);
    vm = WorkoutViewModel(storageService: storage, now: () => now);
  });

  tearDown(() => vm.dispose());

  test('a plan starts on week one and advances with wall time', () {
    vm.startSuggestedPlan();
    expect(vm.currentPlanWeek, 1);

    now = now.add(const Duration(days: 7));
    expect(vm.currentPlanWeek, 2);
    expect(vm.currentTrainingWeek, 2);
  });

  test('the plan start survives a reload', () {
    vm.startSuggestedPlan();
    final startedAt = now;
    vm.dispose();

    now = startedAt.add(const Duration(days: 15));
    vm = WorkoutViewModel(storageService: storage, now: () => now);

    expect(vm.currentPlanWeek, 3);
  });

  test('starting a new plan resets the week', () {
    vm.startSuggestedPlan();
    now = now.add(const Duration(days: 21));
    expect(vm.currentPlanWeek, 4);

    vm.startNewPlan();
    expect(vm.currentPlanWeek, 1);
  });

  test('an existing install without a plan start begins at week one', () async {
    vm.startSuggestedPlan();
    vm.startWorkout();
    final exercise = vm.selectedWorkout!.exercises.first;
    vm.toggleSetCompleted(
      exerciseId: exercise.id,
      setId: exercise.sets.first.id,
    );
    vm.finishWorkout();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(LocalStorageService.keyPlanStartedAt);
    vm.dispose();

    now = now.add(const Duration(days: 90));
    vm = WorkoutViewModel(storageService: storage, now: () => now);

    expect(vm.currentPlanWeek, 1);
  });
}
