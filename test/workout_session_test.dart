import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/sync_delegate.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/logger_view.dart';

/// An AI change that renames Workout A's first exercise.
PlanChange _aiChange(Plan before) {
  final workoutA = before.workouts.first;
  final exercises = List<Exercise>.from(workoutA.exercises)
    ..[0] = workoutA.exercises.first.copyWith(name: 'Front squat');
  return PlanChange(
    id: 'chg-1',
    source: PlanChangeSource.ai,
    clientName: 'Claude',
    summary: 'Back squat → Front squat',
    before: before,
    after: before.copyWith(
      workouts: List<Workout>.from(before.workouts)
        ..[0] = workoutA.copyWith(exercises: exercises),
    ),
    version: 2,
    createdAt: DateTime.now(),
  );
}

/// Counts plan pushes and session uploads; nothing else is used here.
class _RecordingSync implements SyncDelegate {
  int planPushes = 0;
  final sessions = <WorkoutSessionLog>[];

  @override
  bool get isConfigured => true;
  @override
  bool get isRegistered => true;
  @override
  void planEdited() => planPushes++;
  @override
  void sessionSaved(WorkoutSessionLog log) => sessions.add(log);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

bool _hasProgress(Workout w) => w.exercises.any(
  (e) => e.sets.any(
    (s) => s.isCompleted || s.actualWeight != null || s.actualReps != null,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalStorageService storage;
  late WorkoutViewModel vm;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = LocalStorageService(await SharedPreferences.getInstance());
    vm = WorkoutViewModel(storageService: storage);
  });

  tearDown(() => vm.dispose());

  void tickFirstSet() {
    final ex = vm.selectedWorkout!.exercises.first;
    vm.toggleSetCompleted(exerciseId: ex.id, setId: ex.sets.first.id);
  }

  group('set progress per session', () {
    test('logged sets do not carry into the next session', () async {
      vm.startWorkout();
      tickFirstSet();
      final ex = vm.selectedWorkout!.exercises[1];
      vm.updateSetDetails(
        exerciseId: ex.id,
        setId: ex.sets.first.id,
        weight: 42,
        reps: 7,
        markCompleted: false,
      );
      vm.finishWorkout();

      expect(vm.sessionLogs.single.completedSets, hasLength(1));
      expect(_hasProgress(vm.selectedWorkout!), isFalse);
      expect(_hasProgress(storage.getActivePlan()!.workouts.first), isFalse);
      // Hints still come from the session log
      expect(await vm.lastSessionHint('Back squat'), 'last: 100×4');

      vm.startWorkout();
      expect(vm.selectedWorkout!.completedSets, 0);
      vm.finishWorkout();

      expect(vm.sessionLogs, hasLength(1));
      expect(vm.takeMessage(), 'No sets logged');
      expect(await vm.lastSessionHint('Back squat'), 'last: 100×4');
    });

    test('ticking a set after a restart ticks it, not un-ticks it', () {
      vm.startWorkout();
      tickFirstSet();
      vm.finishWorkout();

      vm.startWorkout();
      tickFirstSet();
      expect(
        vm.selectedWorkout!.exercises.first.sets.first.isCompleted,
        isTrue,
      );
      vm.finishWorkout();
      expect(vm.sessionLogs.last.completedSets, hasLength(1));
    });

    test('progress left by a killed session is resumed on start', () {
      vm.startWorkout();
      tickFirstSet();
      vm.dispose(); // app killed mid-workout
      expect(_hasProgress(storage.getActivePlan()!.workouts.first), isTrue);

      vm = WorkoutViewModel(storageService: storage);
      expect(vm.hasActiveSession, isTrue);
      vm.startWorkout();
      expect(vm.selectedWorkout!.completedSets, 1);
      expect(_hasProgress(storage.getActivePlan()!.workouts.first), isTrue);
      vm.discardWorkout();
    });
  });

  group('deleteSession', () {
    test('removes the log from memory and storage', () {
      vm.startWorkout();
      tickFirstSet();
      vm.finishWorkout();
      final id = vm.sessionLogs.single.id;

      vm.deleteSession(id);

      expect(vm.sessionLogs, isEmpty);
      expect(storage.getWorkoutSessionLogs(), isEmpty);
    });
  });

  group('discardWorkout', () {
    test('ends the session without a log and applies held changes', () {
      vm.startWorkout();
      tickFirstSet();
      vm.applyRemoteChange(_aiChange(vm.currentPlan!));
      expect(vm.isHoldingRemotePlan, isTrue);

      vm.discardWorkout();

      expect(vm.isWorkoutActive, isFalse);
      expect(vm.isRestRunning, isFalse);
      expect(vm.sessionLogs, isEmpty);
      expect(storage.getWorkoutSessionLogs(), isEmpty);
      expect(vm.isHoldingRemotePlan, isFalse);
      expect(
        vm.currentPlan!.workouts.first.exercises.first.name,
        'Front squat',
      );
      expect(_hasProgress(vm.selectedWorkout!), isFalse);
      expect(vm.takeMessage(), isNull);

      // A later finish does not log the discarded session
      vm.finishWorkout();
      expect(vm.sessionLogs, isEmpty);
    });

    test('ignores local plan edits during an active session', () {
      vm.startWorkout();
      vm.applyRemoteChange(_aiChange(vm.currentPlan!));
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'Mid-workout');

      expect(vm.currentPlan!.workouts.first.title, 'Workout A');
      vm.discardWorkout();

      expect(
        vm.currentPlan!.workouts.first.exercises.first.name,
        'Front squat',
      );
      expect(vm.takeMessage(), isNull);
    });
  });

  group('leaving the logger', () {
    final navigatorKey = GlobalKey<NavigatorState>();

    Future<void> openLogger(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('today')),
        ),
      );
      vm.startWorkout();
      navigatorKey.currentState!.push(
        MaterialPageRoute(builder: (_) => LoggerView(viewModel: vm)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoggerView), findsOneWidget);
    }

    Future<void> tapBack(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('logger-back-btn')));
      await tester.pumpAndSettle();
    }

    testWidgets('back with no sets discards and leaves', (tester) async {
      await openLogger(tester);
      vm.applyRemoteChange(_aiChange(vm.currentPlan!));

      await tapBack(tester);

      expect(find.byType(LoggerView), findsNothing);
      expect(find.text('today'), findsOneWidget);
      expect(vm.isWorkoutActive, isFalse);
      expect(vm.sessionLogs, isEmpty);
      expect(vm.isHoldingRemotePlan, isFalse);
      expect(
        vm.currentPlan!.workouts.first.exercises.first.name,
        'Front squat',
      );
    });

    testWidgets('system back goes through the same path', (tester) async {
      await openLogger(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LoggerView), findsNothing);
      expect(vm.isWorkoutActive, isFalse);
    });

    testWidgets('back with sets asks: keep training, then discard', (
      tester,
    ) async {
      await openLogger(tester);
      tickFirstSet();
      await tester.pump();

      await tapBack(tester);
      expect(find.text('LEAVE WORKOUT?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('leave-workout-keep')));
      await tester.pumpAndSettle();
      expect(find.byType(LoggerView), findsOneWidget);
      expect(vm.isWorkoutActive, isTrue);
      expect(vm.selectedWorkout!.completedSets, 1);

      await tapBack(tester);
      await tester.tap(find.byKey(const Key('leave-workout-discard')));
      await tester.pumpAndSettle();
      expect(find.byType(LoggerView), findsNothing);
      expect(vm.isWorkoutActive, isFalse);
      expect(vm.sessionLogs, isEmpty);
      expect(vm.selectedWorkout!.completedSets, 0);
    });

    testWidgets('back with sets: finish logs the session', (tester) async {
      await openLogger(tester);
      tickFirstSet();
      await tester.pump();

      await tapBack(tester);
      await tester.tap(find.byKey(const Key('leave-workout-finish')));
      await tester.pumpAndSettle();

      expect(find.byType(LoggerView), findsNothing);
      expect(vm.isWorkoutActive, isFalse);
      expect(vm.sessionLogs.single.completedSets, hasLength(1));
      expect(vm.selectedWorkout!.completedSets, 0);
    });
  });
  group('short on time', () {
    late _RecordingSync sync;
    late String savedPlanJson;

    setUp(() {
      sync = _RecordingSync();
      vm.syncDelegate = sync;
      savedPlanJson = jsonEncode(vm.currentPlan!.toJson());
      vm.startShortOnTimeWorkout();
    });

    void expectSavedPlanUntouched() {
      expect(jsonEncode(vm.currentPlan!.toJson()), savedPlanJson);
      expect(jsonEncode(storage.getActivePlan()!.toJson()), savedPlanJson);
      expect(sync.planPushes, 0);
    }

    test('ticks and edits show on the short workout only', () {
      final full = vm.currentPlan!.workouts[vm.selectedWorkoutIndex];
      expect(vm.selectedWorkout!.title, '${full.title} (Short)');
      expect(vm.selectedWorkout!.totalSets, lessThan(full.totalSets));

      tickFirstSet();
      final ex = vm.selectedWorkout!.exercises.first;
      expect(ex.sets.first.isCompleted, isTrue);
      expect(vm.selectedWorkout!.completedSets, 1);
      expect(vm.restTargetSeconds, ex.restTargetSeconds);

      final hyp = vm.selectedWorkout!.exercises.firstWhere(
        (e) => e.role == ExerciseRole.hyp,
      );
      vm.updateSetDetails(
        exerciseId: hyp.id,
        setId: hyp.sets.first.id,
        weight: 30,
        reps: 10,
        markCompleted: true,
      );
      final logged = vm.selectedWorkout!.exercises
          .firstWhere((e) => e.id == hyp.id)
          .sets
          .first;
      expect(logged.isCompleted, isTrue);
      expect(logged.actualWeight, 30);
      expect(vm.restTargetSeconds, 60);
      expect(vm.selectedWorkout!.completedSets, 2);

      vm.completeCurrentFocusSet();
      expect(vm.selectedWorkout!.completedSets, 3);

      expectSavedPlanUntouched();
    });

    test('finish logs the short session and leaves short mode', () {
      final full = vm.currentPlan!.workouts[vm.selectedWorkoutIndex];
      tickFirstSet();
      final short = vm.selectedWorkout!;
      vm.finishWorkout();

      final log = vm.sessionLogs.single;
      expect(log.workoutKey, full.key);
      expect(log.workoutTitle, short.title);
      expect(log.completedSets.single.setId, short.exercises.first.sets[0].id);
      expect(sync.sessions.single.id, log.id);

      expect(vm.isShortOnTimeMode, isFalse);
      expect(vm.isWorkoutActive, isFalse);
      // Finishing advances to the next workout, never the one just logged.
      expect(vm.selectedWorkout!.title, isNot(full.title));
      expect(_hasProgress(vm.selectedWorkout!), isFalse);
      expectSavedPlanUntouched();
    });

    test('discard leaves short mode without logging', () {
      tickFirstSet();
      vm.discardWorkout();

      expect(vm.isShortOnTimeMode, isFalse);
      expect(vm.isWorkoutActive, isFalse);
      expect(vm.sessionLogs, isEmpty);
      expect(vm.selectedWorkout!.title, isNot(endsWith('(Short)')));
      expect(_hasProgress(vm.selectedWorkout!), isFalse);
      expectSavedPlanUntouched();
    });
  });
}
