import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

WorkoutSessionLog _log({
  required String id,
  required DateTime start,
  required List<CompletedSetLog> sets,
}) {
  return WorkoutSessionLog(
    id: id,
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: start,
    endTime: start.add(const Duration(minutes: 54)),
    durationSeconds: 54 * 60,
    totalVolumeKg: sets.fold(0, (sum, s) => sum + s.weight * s.reps),
    totalSets: sets.length,
    completedSets: sets,
  );
}

CompletedSetLog _set({
  required String id,
  required String exerciseId,
  required String exerciseName,
  required int setNumber,
  required double weight,
  required int reps,
  required DateTime completedAt,
}) {
  return CompletedSetLog(
    setId: id,
    exerciseId: exerciseId,
    exerciseName: exerciseName,
    setNumber: setNumber,
    weight: weight,
    reps: reps,
    unit: WeightUnit.kg,
    completedAt: completedAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalStorageService storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await openSqliteTestStorage();
  });

  tearDown(() async {
    await storage.sqlite?.flush();
  });

  test(
    'calendar month/day queries keep PR badges from earlier history',
    () async {
      final jan = DateTime(2026, 1, 10, 7);
      final feb = DateTime(2026, 2, 5, 7);
      await storage.setWorkoutSessionLogs([
        _log(
          id: 'jan',
          start: jan,
          sets: [
            _set(
              id: 's-jan',
              exerciseId: 'a-sq',
              exerciseName: 'Back squat',
              setNumber: 1,
              weight: 100,
              reps: 4,
              completedAt: jan.add(const Duration(minutes: 50)),
            ),
          ],
        ),
        _log(
          id: 'feb',
          start: feb,
          sets: [
            _set(
              id: 's-feb',
              exerciseId: 'a-sq',
              exerciseName: 'Back squat',
              setNumber: 1,
              weight: 110,
              reps: 4,
              completedAt: feb.add(const Duration(minutes: 50)),
            ),
          ],
        ),
      ]);
      final vm = WorkoutViewModel(
        storageService: storage,
        now: () => DateTime(2026, 2, 15, 12),
      );
      addTearDown(vm.dispose);

      await vm.waitForHistory();
      expect(vm.calendarMonthSessions.map((s) => s.id), ['feb']);
      final febSession = vm.calendarMonthSessions.single;
      expect(febSession.prCount, 1);
      expect(febSession.exercises.single.prBadge, 'PR 125');

      vm.selectCalendarDate(DateTime(2026, 2, 5));
      await vm.waitForHistory();
      expect(vm.selectedDaySessions.map((s) => s.id), ['feb']);
      expect(vm.selectedDaySessions.single.prCount, 1);

      // The direct range API agrees and compares against history before it.
      final between = await vm.pastSessionsBetween(
        DateTime(2026, 2, 1),
        DateTime(2026, 3, 1),
      );
      expect(between.single.prCount, 1);
      final day = await vm.sessionsForDate(DateTime(2026, 2, 5));
      expect(day.single.exercises.single.prBadge, 'PR 125');
    },
  );

  test('weekly volume and e1RM come from the indexed session query', () async {
    final now = DateTime(2026, 3, 15, 12);
    final old = now.subtract(const Duration(days: 20));
    final recent = now.subtract(const Duration(days: 2));
    await storage.setWorkoutSessionLogs([
      _log(
        id: 'old',
        start: old,
        sets: [
          _set(
            id: 'old-sq',
            exerciseId: 'a-sq',
            exerciseName: 'Back squat',
            setNumber: 1,
            weight: 90,
            reps: 4,
            completedAt: old.add(const Duration(minutes: 50)),
          ),
        ],
      ),
      _log(
        id: 'recent',
        start: recent,
        sets: [
          _set(
            id: 'recent-bp',
            exerciseId: 'a-bp',
            exerciseName: 'Bench press',
            setNumber: 1,
            weight: 70,
            reps: 4,
            completedAt: recent.add(const Duration(minutes: 50)),
          ),
          _set(
            id: 'recent-bp-2',
            exerciseId: 'a-bp',
            exerciseName: 'Bench press',
            setNumber: 2,
            weight: 70,
            reps: 4,
            completedAt: recent.add(const Duration(minutes: 50)),
          ),
        ],
      ),
    ]);
    final vm = WorkoutViewModel(storageService: storage, now: () => now);
    addTearDown(vm.dispose);

    await vm.waitForHistory();
    expect(vm.weeklySetsByMuscle[MuscleGroup.chest], 2);
    expect(vm.weeklySetsByMuscle[MuscleGroup.quads], 0);
    expect(
      vm.e1rmEntries.map((e) => e.exerciseName),
      containsAll(['Back squat', 'Bench press']),
    );
    expect(
      vm.e1rmEntries.firstWhere((e) => e.exerciseName == 'Back squat').e1rmKg,
      closeTo(102, 0.01),
    );
  });

  test(
    'per-exercise queries drive hint, last logged and all reps hit',
    () async {
      final exercise =
          SeedData.createGalpinFullBodyPlan().workouts.first.exercises.first;
      final targetReps = exercise.sets.first.targetReps;
      final earlier = DateTime(2026, 4, 1, 7);
      final latest = DateTime(2026, 4, 3, 7);
      await storage.setWorkoutSessionLogs([
        _log(
          id: 'earlier',
          start: earlier,
          sets: [
            _set(
              id: 'earlier-1',
              exerciseId: exercise.id,
              exerciseName: exercise.name,
              setNumber: 1,
              weight: 100,
              reps: targetReps,
              completedAt: earlier.add(const Duration(minutes: 50)),
            ),
          ],
        ),
        _log(
          id: 'latest',
          start: latest,
          sets: [
            _set(
              id: 'latest-1',
              exerciseId: exercise.id,
              exerciseName: exercise.name,
              setNumber: 1,
              weight: 120,
              reps: targetReps,
              completedAt: latest.add(const Duration(minutes: 50)),
            ),
            _set(
              id: 'latest-2',
              exerciseId: exercise.id,
              exerciseName: exercise.name,
              setNumber: 2,
              weight: 115,
              reps: targetReps,
              completedAt: latest.add(const Duration(minutes: 50)),
            ),
          ],
        ),
      ]);
      final vm = WorkoutViewModel(storageService: storage, now: () => latest);
      addTearDown(vm.dispose);

      expect(await vm.lastSessionHintFor(exercise), 'last: 120×$targetReps');
      expect(
        await vm.lastLoggedAtForExercise(exercise),
        DateTime(2026, 4, 3, 7, 50),
      );
      expect(await vm.allRepsHitLastTime(exercise), isTrue);
    },
  );

  test('no-storage fallback matches the SQLite query results', () async {
    final day = DateTime(2026, 5, 4, 7);
    final log = _log(
      id: 'only',
      start: day,
      sets: [
        _set(
          id: 'only-1',
          exerciseId: 'a-sq',
          exerciseName: 'Back squat',
          setNumber: 1,
          weight: 100,
          reps: 4,
          completedAt: day.add(const Duration(minutes: 50)),
        ),
      ],
    );
    await storage.setWorkoutSessionLogs([log]);
    final withStorage = WorkoutViewModel(
      storageService: storage,
      now: () => day,
    );
    final inMemory = WorkoutViewModel(now: () => day);
    addTearDown(withStorage.dispose);
    addTearDown(inMemory.dispose);
    inMemory.setStateForTest(sessionLogs: [log]);

    await withStorage.waitForHistory();
    expect(withStorage.calendarMonthSessions.single.id, 'only');
    expect(inMemory.calendarMonthSessions.single.id, 'only');
    expect(
      await withStorage.lastSessionHint('Back squat'),
      await inMemory.lastSessionHint('Back squat'),
    );
    expect(
      withStorage.weeklySetsByMuscle[MuscleGroup.quads],
      inMemory.weeklySetsByMuscle[MuscleGroup.quads],
    );
  });
}
