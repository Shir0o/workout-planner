import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalStorageService Direct Tests', () {
    late LocalStorageService storageService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      storageService = LocalStorageService(prefs);
    });

    test('Unit defaults to kg, can be set to lb and persisted', () async {
      expect(storageService.getUnit(), WeightUnit.kg);

      await storageService.setUnit(WeightUnit.lb);
      expect(storageService.getUnit(), WeightUnit.lb);

      await storageService.setUnit(WeightUnit.kg);
      expect(storageService.getUnit(), WeightUnit.kg);
    });

    test(
      'Logger view defaults to focus (wp-logger-view), can be set',
      () async {
        expect(storageService.getLoggerView(), 'focus');

        await storageService.setLoggerView('list');
        expect(storageService.getLoggerView(), 'list');

        await storageService.setLoggerView('chips');
        expect(storageService.getLoggerView(), 'chips');
      },
    );

    test('Coaching tips toggle defaults to true, can be toggled', () async {
      expect(storageService.getCoachingTipsEnabled(), isTrue);

      await storageService.setCoachingTipsEnabled(false);
      expect(storageService.getCoachingTipsEnabled(), isFalse);
    });

    test('Progression reminder weeks defaults to 2, can be updated', () async {
      expect(storageService.getProgressionReminderWeeks(), 2);

      await storageService.setProgressionReminderWeeks(4);
      expect(storageService.getProgressionReminderWeeks(), 4);
    });

    test(
      'Onboarding completion defaults to false, can be set and persisted',
      () async {
        expect(storageService.isOnboardingComplete(), isFalse);

        await storageService.setOnboardingComplete(true);
        expect(storageService.isOnboardingComplete(), isTrue);

        await storageService.setOnboardingComplete(false);
        expect(storageService.isOnboardingComplete(), isFalse);
      },
    );

    test('Active Plan JSON serialization & restoration', () async {
      expect(storageService.getActivePlan(), isNull);

      final plan = SeedData.createGalpinFullBodyPlan();
      await storageService.setActivePlan(plan);

      final retrieved = storageService.getActivePlan();
      expect(retrieved, isNotNull);
      expect(retrieved!.id, plan.id);
      expect(retrieved.name, plan.name);
      expect(retrieved.workouts.length, plan.workouts.length);
      expect(
        retrieved.workouts.first.exercises.length,
        plan.workouts.first.exercises.length,
      );
    });

    test('WorkoutSessionLogs append and retrieve properly', () async {
      expect(storageService.getWorkoutSessionLogs(), isEmpty);

      final now = DateTime.now();
      final log = WorkoutSessionLog(
        id: 'session-123',
        workoutKey: 'B',
        workoutTitle: 'Workout B',
        startTime: now.subtract(const Duration(minutes: 45)),
        endTime: now,
        durationSeconds: 2700,
        totalVolumeKg: 3500.5,
        totalSets: 12,
        completedSets: [
          CompletedSetLog(
            setId: 'b-dl-0',
            exerciseId: 'b-dl',
            exerciseName: 'Trap-bar deadlift',
            setNumber: 1,
            weight: 120.0,
            reps: 4,
            unit: WeightUnit.kg,
            completedAt: now,
          ),
        ],
      );

      await storageService.saveWorkoutSessionLog(log);
      final logs = storageService.getWorkoutSessionLogs();
      expect(logs.length, 1);
      expect(logs.first.id, 'session-123');
      expect(logs.first.workoutKey, 'B');
      expect(logs.first.totalVolumeKg, 3500.5);
      expect(logs.first.completedSets.length, 1);
      expect(logs.first.completedSets.first.exerciseName, 'Trap-bar deadlift');
    });

    test('Turn 12: wipeData clears all stored keys', () async {
      await storageService.setUnit(WeightUnit.lb);
      await storageService.setOnboardingComplete(true);
      await storageService.setUserEmail('test@example.com');
      await storageService.setHasAccount(true);

      expect(storageService.getUnit(), WeightUnit.lb);
      expect(storageService.isOnboardingComplete(), isTrue);

      await storageService.wipeData();

      expect(storageService.getUnit(), WeightUnit.kg); // Reverts to default
      expect(storageService.isOnboardingComplete(), isFalse);
      expect(storageService.getUserEmail(), isNull);
    });

    test('Turn 12: Account email and connected AIs persistence', () async {
      expect(storageService.getUserEmail(), isNull);
      await storageService.setUserEmail('alex@hey.com');
      expect(storageService.getUserEmail(), 'alex@hey.com');

      expect(storageService.hasAccount(), isTrue);
      await storageService.setHasAccount(false);
      expect(storageService.hasAccount(), isFalse);

      final ais = [
        const ConnectedAi(id: 'claude', name: 'Claude', lastUsed: '2 h ago'),
      ];
      await storageService.setConnectedAis(ais);
      final retrievedAis = storageService.getConnectedAis();
      expect(retrievedAis, isNotNull);
      expect(retrievedAis!.length, 1);
      expect(retrievedAis.first.name, 'Claude');
    });
  });

  group('WorkoutViewModel LocalStorageService Integration Tests', () {
    test(
      'ViewModel initializes with stored preferences and active plan',
      () async {
        SharedPreferences.setMockInitialValues({
          'unit': 'lb',
          'wp-logger-view': 'chips',
          'coaching_tips_enabled': false,
          'progression_reminder_weeks': 3,
        });
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);

        final viewModel = WorkoutViewModel(storageService: storage);
        expect(viewModel.preferredUnit, WeightUnit.lb);
        expect(viewModel.loggerViewMode, LoggerViewMode.chips);
        expect(viewModel.coachingTipsEnabled, isFalse);
        expect(viewModel.progressionReminderWeeks, 3);
        expect(viewModel.currentPlan, isNotNull);

        viewModel.dispose();
      },
    );

    test('ViewModel mutations persist to storage', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LocalStorageService(prefs);

      final viewModel = WorkoutViewModel(storageService: storage);

      viewModel.toggleWeightUnit();
      expect(storage.getUnit(), WeightUnit.lb);

      viewModel.setLoggerViewMode(LoggerViewMode.focus);
      expect(storage.getLoggerView(), 'focus');

      viewModel.setCoachingTipsEnabled(false);
      expect(storage.getCoachingTipsEnabled(), isFalse);

      viewModel.setProgressionReminderWeeks(4);
      expect(storage.getProgressionReminderWeeks(), 4);

      // Completing a set persists the updated plan
      final workout = viewModel.selectedWorkout!;
      final ex = workout.exercises.first;
      final s = ex.sets.first;
      viewModel.toggleSetCompleted(exerciseId: ex.id, setId: s.id);

      final savedPlan = storage.getActivePlan();
      expect(savedPlan, isNotNull);
      final savedSet = savedPlan!
          .workouts[viewModel.selectedWorkoutIndex]
          .exercises
          .first
          .sets
          .first;
      expect(savedSet.isCompleted, isTrue);

      viewModel.dispose();
    });

    test('Finish workout persists WorkoutSessionLog', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LocalStorageService(prefs);

      final viewModel = WorkoutViewModel(storageService: storage);
      viewModel.startWorkout();

      // Complete 1 set
      final workout = viewModel.selectedWorkout!;
      final ex = workout.exercises.first;
      final s = ex.sets.first;
      viewModel.toggleSetCompleted(exerciseId: ex.id, setId: s.id);

      viewModel.finishWorkout();

      expect(viewModel.isWorkoutActive, isFalse);
      expect(storage.getWorkoutSessionLogs().length, 1);
      final loggedSession = storage.getWorkoutSessionLogs().first;
      expect(loggedSession.workoutKey, workout.key);
      expect(loggedSession.totalSets, 1);
      expect(loggedSession.completedSets.first.exerciseId, ex.id);

      viewModel.dispose();
    });
  });
}
