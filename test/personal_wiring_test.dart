import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/data_export_service.dart';
import 'package:workout_planner/data/services/data_import_service.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/theme/app_theme.dart';
import 'package:workout_planner/ui/view_models/sync_delegate.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/edit_set_bottom_sheet.dart';

class RecordingSync implements SyncDelegate {
  final List<WorkoutSessionLog> sessions = [];
  final List<String> deleted = [];

  @override
  bool get isConfigured => true;
  @override
  String get serverOrigin => 'https://api.test';
  @override
  bool get isRegistered => true;
  @override
  void planEdited() {}
  @override
  void sessionSaved(WorkoutSessionLog log) => sessions.add(log);
  @override
  void sessionDeleted(String id) => deleted.add(id);
  @override
  Future<NewAiConnection> connectAi({
    required String clientName,
    required bool canWrite,
  }) async => throw UnimplementedError();
  @override
  Future<List<ConnectedAi>> listAis() async => [];
  @override
  Future<ConnectedAi> setAiWriteAccess(String id, bool canWrite) async =>
      throw UnimplementedError();
  @override
  Future<void> revokeAi(String id) async {}
  @override
  Future<void> revokeAllAis() async {}
  @override
  Future<Entitlement?> fetchEntitlement() async => null;
  @override
  Future<Entitlement> startTrial() async => Entitlement.free;
  @override
  Future<Entitlement> verifyPurchase({
    required String platform,
    required String productId,
    required String receipt,
  }) async => Entitlement.free;
  @override
  Future<List<HeldAiEdit>> listHeldEdits() async => [];
  @override
  Future<Plan?> applyHeldEdit(String id) async => null;
  @override
  Future<void> dismissHeldEdit(String id) async {}
  @override
  Future<String?> createRecoveryCode() async => null;
  @override
  Future<bool> recoverAccount(String code) async => false;
  @override
  Future<bool> deleteAccount() async => true;
}

WorkoutSessionLog logAt(
  DateTime end, {
  String id = 's1',
  String exercise = 'Back squat',
  int reps = 4,
}) {
  return WorkoutSessionLog(
    id: id,
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: end.subtract(const Duration(hours: 1)),
    endTime: end,
    durationSeconds: 3600,
    totalVolumeKg: 400,
    totalSets: 1,
    completedSets: [
      CompletedSetLog(
        setId: '$id-set',
        exerciseId: 'a-sq',
        exerciseName: exercise,
        setNumber: 1,
        weight: 100,
        reps: reps,
        unit: WeightUnit.kg,
        completedAt: end,
      ),
    ],
  );
}

Future<LocalStorageService> freshStorage() async {
  SharedPreferences.setMockInitialValues({});
  return LocalStorageService(await SharedPreferences.getInstance());
}

void main() {
  test('finishing advances to the next workout', () {
    final vm = WorkoutViewModel();
    vm.startWorkout();
    final finished = vm.selectedWorkout!;
    final exercise = finished.exercises.first;
    vm.toggleSetCompleted(
      exerciseId: exercise.id,
      setId: exercise.sets.first.id,
    );

    vm.finishWorkout();

    expect(vm.sessionLogs, hasLength(1));
    expect(vm.selectedWorkout!.id, isNot(finished.id));
    expect(vm.selectedWorkoutIndex, isNot(0));
  });

  test('the focus button finishes when every set is done', () {
    final vm = WorkoutViewModel();
    vm.startWorkout();
    final workout = vm.selectedWorkout!;
    for (final exercise in workout.exercises) {
      for (final set in exercise.sets) {
        vm.toggleSetCompleted(exerciseId: exercise.id, setId: set.id);
      }
    }

    vm.completeCurrentFocusSet();

    expect(vm.isWorkoutActive, isFalse);
    expect(vm.hasActiveSession, isFalse);
    expect(vm.sessionLogs, hasLength(1));
  });

  test(
    'no lift is due for progression on day one, one is after the interval',
    () async {
      final now = DateTime(2026, 10, 25, 10);
      final storage = await freshStorage();
      await storage.setWorkoutSessionLogs([
        logAt(now.subtract(const Duration(days: 5))),
      ]);
      final fresh = WorkoutViewModel(storageService: storage, now: () => now);
      final backSquat = fresh.currentPlan!.workouts.first.exercises.first;
      expect(backSquat.canProgress, isFalse);

      await storage.setWorkoutSessionLogs([
        logAt(now.subtract(const Duration(days: 15))),
      ]);
      final due = WorkoutViewModel(storageService: storage, now: () => now);
      expect(
        due.currentPlan!.workouts.first.exercises.first.canProgress,
        isTrue,
      );
    },
  );

  test(
    'progressing by reps and sets changes the plan, not only the weight',
    () {
      final vm = WorkoutViewModel();
      final exercise = vm.selectedWorkout!.exercises.first;
      final reps = exercise.sets.first.targetReps;
      final sets = exercise.sets.length;

      vm.progressExercise(exerciseId: exercise.id, newReps: reps + 1);
      var updated = vm.selectedWorkout!.exercises.first;
      expect(updated.sets.every((s) => s.targetReps == reps + 1), isTrue);
      expect(updated.meta, contains('${reps + 1}'));

      vm.progressExercise(exerciseId: exercise.id, newSets: sets + 1);
      updated = vm.selectedWorkout!.exercises.first;
      expect(updated.sets, hasLength(sets + 1));
      expect(updated.sets.last.targetReps, reps + 1);
      expect(updated.sets.last.targetWeight, updated.sets.first.targetWeight);
    },
  );

  test('adding a set to hypertrophy lifts changes the plan', () {
    final vm = WorkoutViewModel();
    final before = vm.selectedWorkout!.exercises
        .where((e) => e.role == ExerciseRole.hyp)
        .fold<int>(0, (n, e) => n + e.sets.length);

    final changed = vm.addSetToHypertrophyLifts();

    expect(changed, greaterThan(0));
    final after = vm.selectedWorkout!.exercises
        .where((e) => e.role == ExerciseRole.hyp)
        .fold<int>(0, (n, e) => n + e.sets.length);
    expect(after, before + changed);
  });

  test(
    'an import keeps the block week and uploads imported sessions',
    () async {
      final now = DateTime(2026, 10, 25, 10);
      final storage = await freshStorage();
      final sync = RecordingSync();
      final vm = WorkoutViewModel(
        storageService: storage,
        syncDelegate: sync,
        now: () => now,
      );
      final started = now.subtract(const Duration(days: 21));
      final json = DataExportService.generateJson(
        activePlan: SeedData.createGalpinFullBodyPlan(),
        otherPlans: const [],
        sessionLogs: [logAt(now, id: 'imported')],
        preferredUnit: WeightUnit.kg,
        loggerView: 'list',
        progressionReminderWeeks: 2,
        coachingTipsEnabled: true,
        planStartedAt: started,
      );
      final bundle = DataImportService.parse(json);

      expect(bundle.planStartedAt, isNotNull);
      expect(vm.importBundle(bundle), isTrue);

      expect(vm.currentPlanWeek, 4);
      expect(sync.sessions.map((s) => s.id), contains('imported'));
    },
  );

  test('a finished block reports complete and can start over', () async {
    final now = DateTime(2026, 10, 25, 10);
    final storage = await freshStorage();
    await storage.setActivePlan(SeedData.createGalpinFullBodyPlan());
    await storage.setPlanStartedAt(now.subtract(const Duration(days: 13 * 7)));
    final vm = WorkoutViewModel(storageService: storage, now: () => now);

    expect(vm.currentPlanWeek, vm.currentPlan!.totalWeeks);
    expect(vm.isPlanBlockComplete, isTrue);

    vm.startNextBlock();

    expect(vm.isPlanBlockComplete, isFalse);
    expect(vm.currentPlanWeek, 1);
  });

  test('lb users get lb labels right after onboarding', () async {
    final storage = await freshStorage();
    await storage.setUnit(WeightUnit.lb);
    final vm = WorkoutViewModel(storageService: storage);

    vm.completeOnboarding(chosenPlan: SeedData.createGalpinFullBodyPlan());

    expect(vm.currentPlan!.workouts.first.exercises.first.meta, contains('lb'));
  });

  test('a manual plan takes its name, length and source', () {
    final vm = WorkoutViewModel();
    vm.startNewPlan(
      name: 'Upper/Lower',
      totalWeeks: 8,
      sourceCitation: 'Custom Plan',
    );

    expect(vm.currentPlan!.name, 'Upper/Lower');
    expect(vm.currentPlan!.totalWeeks, 8);
    expect(vm.currentPlan!.sourceCitation, 'Custom Plan');
  });

  test('re-running onboarding archives the plan it replaces', () {
    final vm = WorkoutViewModel();
    final previous = vm.currentPlan!.id;

    expect(
      vm.completeOnboarding(chosenPlan: SeedData.createBlankPlan()),
      isTrue,
    );

    expect(vm.otherPlans.map((p) => p.id), contains(previous));
  });

  test('two sessions on one day are both reachable', () async {
    final day = DateTime(2026, 10, 20, 18);
    final vm = WorkoutViewModel();
    vm.setStateForTest(
      sessionLogs: [
        logAt(day, id: 'morning'),
        logAt(day.add(const Duration(hours: 6)), id: 'evening'),
      ],
    );

    expect((await vm.sessionsForDate(day)).map((s) => s.id), [
      'morning',
      'evening',
    ]);
    vm.selectCalendarDate(day);
    expect(vm.selectedDaySessions, hasLength(2));
  });

  test('a rest timer survives an app restart', () async {
    final start = DateTime(2026, 10, 25, 10);
    var now = start;
    final storage = await freshStorage();
    final vm = WorkoutViewModel(storageService: storage, now: () => now);
    vm.startWorkout();
    vm.toggleRestTimer();

    now = start.add(const Duration(seconds: 30));
    final restarted = WorkoutViewModel(storageService: storage, now: () => now);

    expect(restarted.hasActiveSession, isTrue);
    expect(restarted.isRestRunning, isTrue);
    expect(restarted.restElapsedSeconds, 30);
    expect(restarted.restTargetSeconds, vm.restTargetSeconds);
  });

  testWidgets('Edit Set saves actuals without marking the set done', (
    tester,
  ) async {
    final vm = WorkoutViewModel();
    vm.startWorkout();
    final exercise = vm.selectedWorkout!.exercises.first;
    final set = exercise.sets.first;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: EditSetBottomSheet(
            viewModel: vm,
            exercise: exercise,
            workoutSet: set,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('edit-set-save-btn')));
    await tester.pumpAndSettle();

    final saved = vm.selectedWorkout!.exercises.first.sets.first;
    expect(saved.isCompleted, isFalse);
    expect(saved.actualWeight, isNotNull);
    expect(saved.actualReps, isNotNull);
    vm.dispose();
  });
}
