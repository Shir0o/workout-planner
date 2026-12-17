import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/logger_view.dart';
import 'package:workout_planner/ui/views/today_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalStorageService storage;
  late DateTime now;
  late WorkoutViewModel vm;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = LocalStorageService(await SharedPreferences.getInstance());
    now = DateTime(2026, 10, 24, 7);
    vm = WorkoutViewModel(storageService: storage, now: () => now);
  });

  tearDown(() => vm.dispose());

  void tickFirstSet(WorkoutViewModel target) {
    final ex = target.selectedWorkout!.exercises.first;
    target.toggleSetCompleted(exerciseId: ex.id, setId: ex.sets.first.id);
  }

  test('resumes an interrupted workout with its sets and elapsed time', () {
    vm.startWorkout();
    tickFirstSet(vm);
    final startedAt = vm.workoutStartTime!;
    vm.dispose();

    now = startedAt.add(const Duration(minutes: 12, seconds: 5));
    vm = WorkoutViewModel(storageService: storage, now: () => now);

    expect(vm.hasActiveSession, isTrue);
    expect(vm.isWorkoutActive, isTrue);
    expect(vm.sessionDurationSeconds, 725);
    expect(vm.selectedWorkout!.completedSets, 1);

    vm.startWorkout();
    expect(vm.selectedWorkout!.completedSets, 1);
  });

  test('finishing a resumed workout logs the wall-clock duration', () {
    vm.startWorkout();
    tickFirstSet(vm);
    final startedAt = vm.workoutStartTime!;
    vm.dispose();

    now = startedAt.add(const Duration(minutes: 12, seconds: 5));
    vm = WorkoutViewModel(storageService: storage, now: () => now);
    vm.finishWorkout();

    expect(vm.sessionLogs.single.durationSeconds, 725);
    expect(vm.hasActiveSession, isFalse);
    expect(storage.getActiveSession(), isNull);
  });

  test('rest timer stops at its target', () {
    vm.startWorkout();
    vm.resetRestTimer(60);
    vm.toggleRestTimer();
    expect(vm.isRestRunning, isTrue);

    now = now.add(const Duration(seconds: 61));
    vm.tickClocksForTest();

    expect(vm.isRestRunning, isFalse);
    expect(vm.restElapsedSeconds, 60);
    expect(vm.isRestComplete, isTrue);
  });

  test('starting a rest again after it finished resets the count', () {
    vm.startWorkout();
    vm.resetRestTimer(1);
    vm.toggleRestTimer();
    now = now.add(const Duration(seconds: 2));
    vm.tickClocksForTest();
    expect(vm.isRestComplete, isTrue);

    vm.toggleRestTimer();
    expect(vm.isRestRunning, isTrue);
    expect(vm.restElapsedSeconds, 0);
  });

  test('finishing with no completed sets does not log a session', () {
    vm.startWorkout();
    vm.finishWorkout();

    expect(vm.sessionLogs, isEmpty);
    expect(vm.hasActiveSession, isFalse);
  });

  test('the early-rest tip waits for a second strength set', () {
    vm.startWorkout();
    tickFirstSet(vm);
    expect(vm.showEarlyRestTip, isFalse);

    final exercise = vm.selectedWorkout!.exercises.first;
    vm.toggleSetCompleted(exerciseId: exercise.id, setId: exercise.sets[1].id);
    expect(vm.showEarlyRestTip, isTrue);
  });

  test('a short-on-time session resumes its logged sets', () {
    vm.startShortOnTimeWorkout();
    final exercise = vm.selectedWorkout!.exercises.first;
    vm.toggleSetCompleted(
      exerciseId: exercise.id,
      setId: exercise.sets.first.id,
    );
    final startedAt = vm.workoutStartTime!;
    vm.dispose();

    now = startedAt.add(const Duration(minutes: 3));
    vm = WorkoutViewModel(storageService: storage, now: () => now);

    expect(vm.isShortOnTimeMode, isTrue);
    expect(vm.selectedWorkout!.title, endsWith('(Short)'));
    expect(vm.selectedWorkout!.completedSets, 1);
  });

  test('plan changes are blocked during an active session', () {
    vm.startWorkout();
    final original = vm.currentPlan!;

    vm.startNewPlan();
    expect(vm.currentPlan!.id, original.id);

    vm.activatePlan(SeedData.createBlankPlan());
    expect(vm.currentPlan!.id, original.id);

    expect(vm.deleteWorkout(original.workouts.first.id), isFalse);
    expect(vm.currentPlan!.workouts, hasLength(original.workouts.length));
  });

  testWidgets('Today offers a resume action for an interrupted workout', (
    tester,
  ) async {
    vm.startWorkout();
    tickFirstSet(vm);
    final startedAt = vm.workoutStartTime!;
    vm.dispose();

    now = startedAt.add(const Duration(minutes: 3));
    vm = WorkoutViewModel(storageService: storage, now: () => now);
    vm.selectWorkout(1);
    await tester.pumpWidget(MaterialApp(home: TodayView(viewModel: vm)));
    await tester.pump();

    expect(find.text('RESUME WORKOUT A'), findsOneWidget);
    expect(find.textContaining('IN PROGRESS · WORKOUT A'), findsOneWidget);

    await tester.tap(find.text('RESUME WORKOUT A'));
    await tester.pumpAndSettle();

    expect(find.byType(LoggerView), findsOneWidget);
    expect(find.textContaining('1 OF 17 SETS'), findsOneWidget);

    vm.discardWorkout();
  });
}
