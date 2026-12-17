import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/logger_view.dart';
import 'package:workout_planner/ui/views/today_view.dart';

/// Galpin plan with Workout A's first exercise renamed to [name].
Plan _planWithFirstExercise(Plan plan, String name) {
  final workoutA = plan.workouts.first;
  final exercises = List<Exercise>.from(workoutA.exercises)
    ..[0] = workoutA.exercises.first.copyWith(name: name, changedByAi: true);
  return plan.copyWith(
    workouts: List<Workout>.from(plan.workouts)
      ..[0] = workoutA.copyWith(exercises: exercises),
  );
}

PlanChange _aiChange(
  Plan before, {
  String id = 'chg-1',
  String newName = 'Front squat',
  int? version = 3,
}) {
  return PlanChange(
    id: id,
    source: PlanChangeSource.ai,
    clientName: 'ChatGPT',
    summary: 'Back squat → $newName. Same sets and weight.',
    before: before,
    after: _planWithFirstExercise(before, newName),
    version: version,
    createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
  );
}

/// [plan] with Workout A's exercise [index] renamed and marked by AI.
Plan _renamed(Plan plan, int index, String name) {
  final workoutA = plan.workouts.first;
  final exercises = List<Exercise>.from(workoutA.exercises)
    ..[index] = workoutA.exercises[index].copyWith(
      name: name,
      changedByAi: true,
      aiChangeDescription: 'Renamed to $name',
    );
  return plan.copyWith(
    workouts: List<Workout>.from(plan.workouts)
      ..[0] = workoutA.copyWith(exercises: exercises),
  );
}

PlanChange _change(String id, Plan? before, Plan after, {DateTime? at}) {
  return PlanChange(
    id: id,
    source: PlanChangeSource.ai,
    clientName: 'Claude',
    summary: 'Change $id',
    before: before,
    after: after,
    createdAt: at ?? DateTime.now(),
  );
}

/// A create_plan result: new plan, workout and exercise ids, all marked.
Plan _brandNewPlan(Plan base) {
  return base.copyWith(
    id: 'new-plan',
    workouts: [
      for (final w in base.workouts)
        w.copyWith(
          id: 'new-${w.id}',
          exercises: [
            for (final e in w.exercises)
              e.copyWith(id: 'new-${e.id}', changedByAi: true),
          ],
        ),
    ],
  );
}

String _firstExerciseName(WorkoutViewModel vm) =>
    vm.currentPlan!.workouts.first.exercises.first.name;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Plan basePlan;
  late WorkoutViewModel viewModel;

  setUp(() {
    basePlan = SeedData.createGalpinFullBodyPlan();
    viewModel = WorkoutViewModel();
  });

  tearDown(() {
    viewModel.dispose();
  });

  group('PlanChange view model', () {
    test('applyRemoteChange adopts the new plan and exposes the change', () {
      expect(viewModel.latestAiChange, isNull);

      viewModel.applyRemoteChange(_aiChange(basePlan));

      expect(_firstExerciseName(viewModel), 'Front squat');
      expect(viewModel.latestAiChange?.id, 'chg-1');
      expect(viewModel.pendingRemoteChange, isNull);

      // Re-delivering the same change id is a no-op
      viewModel.applyRemoteChange(_aiChange(basePlan, newName: 'Box squat'));
      expect(_firstExerciseName(viewModel), 'Front squat');
      expect(viewModel.planChanges.length, 1);
    });

    test('app-sourced changes do not drive the AI card', () {
      viewModel.applyRemoteChange(
        _aiChange(basePlan).copyWith(source: PlanChangeSource.app),
      );
      expect(_firstExerciseName(viewModel), 'Front squat');
      expect(viewModel.latestAiChange, isNull);
    });

    test('undoChange restores before and hides the card', () async {
      viewModel.applyRemoteChange(_aiChange(basePlan));
      await viewModel.undoChange('chg-1');

      expect(_firstExerciseName(viewModel), 'Back squat');
      expect(viewModel.latestAiChange, isNull);
      expect(viewModel.planChanges.single.undone, isTrue);
    });

    test('dismissChange hides the card but keeps the plan', () {
      viewModel.applyRemoteChange(_aiChange(basePlan));
      viewModel.dismissChange('chg-1');

      expect(viewModel.latestAiChange, isNull);
      expect(_firstExerciseName(viewModel), 'Front squat');
      expect(viewModel.planChanges.single.dismissed, isTrue);
    });

    test('mid-workout change is held and applied on finish', () {
      viewModel.startWorkout();
      viewModel.applyRemoteChange(_aiChange(basePlan));

      expect(_firstExerciseName(viewModel), 'Back squat');
      expect(viewModel.pendingRemoteChange?.id, 'chg-1');
      expect(viewModel.latestAiChange?.id, 'chg-1');

      viewModel.finishWorkout();

      expect(_firstExerciseName(viewModel), 'Front squat');
      expect(viewModel.pendingRemoteChange, isNull);
    });

    test('undoing a held change drops it without touching the plan', () async {
      viewModel.startWorkout();
      viewModel.applyRemoteChange(_aiChange(basePlan));
      await viewModel.undoChange('chg-1');
      viewModel.finishWorkout();

      expect(_firstExerciseName(viewModel), 'Back squat');
      expect(viewModel.pendingRemoteChange, isNull);
      expect(viewModel.latestAiChange, isNull);
    });

    test('undo mid-workout keeps sets already logged', () async {
      viewModel.applyRemoteChange(_aiChange(basePlan));
      viewModel.startWorkout();
      final ex = viewModel.selectedWorkout!.exercises[1];
      viewModel.toggleSetCompleted(exerciseId: ex.id, setId: ex.sets.first.id);

      await viewModel.undoChange('chg-1');

      expect(_firstExerciseName(viewModel), 'Back squat');
      expect(
        viewModel.selectedWorkout!.exercises[1].sets.first.isCompleted,
        isTrue,
      );
    });

    test('remoteUndo result wins over the local before plan', () async {
      final serverPlan = _planWithFirstExercise(basePlan, 'Safety-bar squat');
      PlanChange? undoneRemotely;
      viewModel.remoteUndo = (change) async {
        undoneRemotely = change;
        return serverPlan;
      };

      viewModel.applyRemoteChange(_aiChange(basePlan));
      await viewModel.undoChange('chg-1');

      expect(undoneRemotely?.id, 'chg-1');
      expect(_firstExerciseName(viewModel), 'Safety-bar squat');
      expect(viewModel.latestAiChange, isNull);
    });

    test('remoteUndo returning null falls back to before', () async {
      viewModel.remoteUndo = (_) async => null;
      viewModel.applyRemoteChange(_aiChange(basePlan));
      await viewModel.undoChange('chg-1');
      expect(_firstExerciseName(viewModel), 'Back squat');
    });

    test('remoteUndo failure leaves the change and plan untouched', () async {
      viewModel.remoteUndo = (_) async => throw StateError('409');
      viewModel.applyRemoteChange(_aiChange(basePlan));

      expect(await viewModel.undoChange('chg-1'), isFalse);
      expect(_firstExerciseName(viewModel), 'Front squat');
      expect(viewModel.latestAiChange?.id, 'chg-1');
    });

    test('relativeTimeLabel formats the card header time', () {
      final now = DateTime(2026, 10, 21, 12);
      String label(Duration ago) =>
          viewModel.relativeTimeLabel(now.subtract(ago), now: now);
      expect(label(const Duration(seconds: 20)), 'JUST NOW');
      expect(label(const Duration(minutes: 2)), '2 MIN AGO');
      expect(label(const Duration(hours: 3)), '3 H AGO');
      expect(label(const Duration(days: 4)), '4 D AGO');
    });
  });

  group('PlanChange persistence', () {
    test('toJson/fromJson round-trips all fields', () {
      final change = _aiChange(basePlan)
          .copyWith(undone: true, dismissed: true);
      final copy = PlanChange.fromJson(change.toJson());

      expect(copy.toJson(), change.toJson());
      expect(copy.source, PlanChangeSource.ai);
      expect(change.toJson()['source'], 'ai');
      expect(copy.version, 3);
      expect(copy.after.workouts.first.exercises.first.name, 'Front squat');
    });

    test('fromJson accepts the server undoneAt field', () {
      final json = _aiChange(basePlan).toJson()
        ..remove('undone')
        ..remove('dismissed')
        ..['undoneAt'] = '2026-10-21T10:00:00Z';
      final change = PlanChange.fromJson(json);
      expect(change.undone, isTrue);
      expect(change.dismissed, isFalse);
    });

    test('storage keeps the most recent changes, oldest dropped', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await openSqliteTestStorage();
      final changes = List.generate(
        LocalStorageService.maxPlanChanges + 5,
        (i) => _aiChange(basePlan, id: 'chg-$i', version: i),
      );

      await storage.setPlanChanges(changes);
      final loaded = storage.getPlanChanges();

      expect(loaded.length, LocalStorageService.maxPlanChanges);
      expect(loaded.first.id, 'chg-5');
      expect(loaded.last.id, 'chg-${changes.length - 1}');
      expect(loaded.last.toJson(), changes.last.toJson());
    });

    test('view model reloads changes, undo state and plan', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await openSqliteTestStorage();
      final vm = WorkoutViewModel(storageService: storage);
      vm.completeOnboarding(chosenPlan: basePlan);
      vm.applyRemoteChange(_aiChange(basePlan, id: 'chg-a'));
      vm.applyRemoteChange(
        _aiChange(
          _planWithFirstExercise(basePlan, 'Front squat'),
          id: 'chg-b',
          newName: 'Pause squat',
        ),
      );
      vm.dismissChange('chg-b');
      vm.dispose();

      final reloaded = WorkoutViewModel(storageService: storage);
      expect(reloaded.planChanges.map((c) => c.id), ['chg-a', 'chg-b']);
      expect(reloaded.latestAiChange?.id, 'chg-a');
      expect(_firstExerciseName(reloaded), 'Pause squat');
      reloaded.dispose();
    });

    test('a change held when the app closed applies on next launch', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await openSqliteTestStorage();
      final vm = WorkoutViewModel(storageService: storage);
      vm.completeOnboarding(chosenPlan: basePlan);
      vm.startWorkout();
      vm.applyRemoteChange(_aiChange(basePlan));
      expect(storage.getPendingPlanChangeId(), 'chg-1');
      vm.dispose(); // app killed mid-workout

      final reloaded = WorkoutViewModel(storageService: storage);
      expect(_firstExerciseName(reloaded), 'Front squat');
      expect(reloaded.pendingRemoteChange, isNull);
      expect(storage.getPendingPlanChangeId(), isNull);
      reloaded.dispose();
    });
  });

  group('AI changes scoped to exercises', () {
    test('touchedExerciseIds ignores set progress and AI markers', () {
      final ids = basePlan.workouts.first.exercises.map((e) => e.id).toList();
      final progressed = basePlan.copyWith(
        workouts: [
          for (final w in basePlan.workouts)
            w.copyWith(
              exercises: [
                for (final e in w.exercises)
                  e.copyWith(
                    changedByAi: true,
                    sets: [
                      for (final s in e.sets)
                        s.copyWith(isCompleted: true, actualReps: 1),
                    ],
                  ),
              ],
            ),
        ],
      );
      final change = _change('c', progressed, _renamed(basePlan, 1, 'Dips'));
      expect(viewModel.touchedExerciseIds(change), {ids[1]});

      final added = basePlan.copyWith(
        workouts: List<Workout>.from(basePlan.workouts)
          ..[0] = basePlan.workouts.first.copyWith(
            exercises: [
              ...basePlan.workouts.first.exercises,
              basePlan.workouts.first.exercises.first.copyWith(id: 'added'),
            ],
          ),
      );
      expect(viewModel.touchedExerciseIds(_change('d', basePlan, added)), {
        'added',
      });
    });

    test('a whole new plan touches no single exercise', () {
      final fresh = _brandNewPlan(basePlan);
      expect(viewModel.touchedExerciseIds(_change('a', null, fresh)), isEmpty);
      expect(
        viewModel.touchedExerciseIds(_change('b', basePlan, fresh)),
        isEmpty,
      );
    });

    test('applying a change clears older AI markers locally', () {
      final first = _renamed(basePlan, 0, 'Front squat');
      viewModel.applyRemoteChange(_change('c1', basePlan, first));
      viewModel.applyRemoteChange(
        _change('c2', first, _renamed(first, 1, 'Dips')),
      );

      final exercises = viewModel.currentPlan!.workouts.first.exercises;
      expect(exercises[0].name, 'Front squat');
      expect(exercises[0].changedByAi, isFalse);
      expect(exercises[0].aiChangeDescription, isNull);
      expect(exercises[1].changedByAi, isTrue);
      expect(exercises[1].aiChangeDescription, 'Renamed to Dips');
      expect(viewModel.latestAiChangeExerciseIds, {exercises[1].id});
    });

    testWidgets('logger shows CHANGED BY and Undo only where it changed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final first = _renamed(basePlan, 0, 'Front squat');
      viewModel.applyRemoteChange(_change('c1', basePlan, first));
      viewModel.applyRemoteChange(
        _change('c2', first, _renamed(first, 1, 'Dips')),
      );

      await tester.pumpWidget(
        MaterialApp(home: LoggerView(viewModel: viewModel)),
      );
      await tester.pump();

      expect(find.byKey(const Key('logger-ai-change-0')), findsNothing);
      expect(find.byKey(const Key('logger-ai-change-1')), findsOneWidget);
      expect(find.text('CHANGED BY CLAUDE'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pump();

      // Undid c2 (Dips), not c1 (Front squat)
      final exercises = viewModel.currentPlan!.workouts.first.exercises;
      expect(exercises[1].name, basePlan.workouts.first.exercises[1].name);
      expect(exercises[0].name, 'Front squat');
      expect(viewModel.planChanges.map((c) => c.undone), [false, true]);
    });

    testWidgets('a whole new plan gets only the card-level Undo', (
      tester,
    ) async {
      viewModel.applyRemoteChange(
        _change('c1', basePlan, _brandNewPlan(basePlan)),
      );

      await tester.pumpWidget(
        MaterialApp(home: LoggerView(viewModel: viewModel)),
      );
      await tester.pump();
      expect(find.textContaining('CHANGED BY'), findsNothing);
      expect(find.text('Undo'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(home: TodayView(viewModel: viewModel)),
      );
      await tester.pump();
      expect(find.byKey(const Key('ai-change-undo')), findsOneWidget);
    });

    test('churn tip counts exercises changed this week', () {
      var plan = basePlan;
      for (var i = 0; i < 2; i++) {
        final next = _renamed(plan, i, 'Lift $i');
        viewModel.applyRemoteChange(_change('c$i', plan, next));
        plan = next;
      }
      expect(viewModel.hasRapidPlanChanges, isFalse);

      // Older than this week: not counted
      final old = _renamed(plan, 2, 'Old lift');
      viewModel.applyRemoteChange(
        _change(
          'old',
          plan,
          old,
          at: DateTime.now().subtract(const Duration(days: 8)),
        ),
      );
      expect(viewModel.hasRapidPlanChanges, isFalse);

      viewModel.applyRemoteChange(
        _change('c3', old, _renamed(old, 3, 'Lift 3')),
      );
      expect(viewModel.hasRapidPlanChanges, isTrue);
    });

    test('churn tip ignores a whole new plan and undone changes', () async {
      final fresh = _brandNewPlan(basePlan);
      viewModel.applyRemoteChange(_change('new', null, fresh));
      viewModel.applyRemoteChange(
        _change('again', fresh, _brandNewPlan(fresh)),
      );
      expect(viewModel.hasRapidPlanChanges, isFalse);

      var plan = viewModel.currentPlan!;
      for (var i = 0; i < 3; i++) {
        final next = _renamed(plan, i, 'Lift $i');
        viewModel.applyRemoteChange(_change('c$i', plan, next));
        plan = next;
      }
      expect(viewModel.hasRapidPlanChanges, isTrue);
      await viewModel.undoChange('c2');
      expect(viewModel.hasRapidPlanChanges, isFalse);
    });
  });

  group('AI change card', () {
    testWidgets('shows client, time and summary; dismiss hides it', (
      tester,
    ) async {
      viewModel.applyRemoteChange(_aiChange(basePlan));

      await tester.pumpWidget(
        MaterialApp(home: TodayView(viewModel: viewModel)),
      );
      await tester.pump();

      expect(find.byKey(const Key('ai-change-card')), findsOneWidget);
      expect(find.text('CHATGPT CHANGED THIS · 5 MIN AGO'), findsOneWidget);
      expect(
        find.text('Back squat → Front squat. Same sets and weight.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ai-change-pending-note')), findsNothing);

      await tester.tap(find.byKey(const Key('ai-change-dismiss')));
      await tester.pump();
      expect(find.byKey(const Key('ai-change-card')), findsNothing);
    });

    testWidgets('says a held change applies after this workout', (
      tester,
    ) async {
      viewModel.startWorkout();
      viewModel.applyRemoteChange(_aiChange(basePlan));

      await tester.pumpWidget(
        MaterialApp(home: TodayView(viewModel: viewModel)),
      );
      await tester.pump();

      expect(find.text('Applies after this workout.'), findsOneWidget);

      viewModel.finishWorkout();
      await tester.pump();
      expect(find.text('Applies after this workout.'), findsNothing);
    });

    testWidgets('hides Undo when the change created the first plan', (
      tester,
    ) async {
      final change = _aiChange(basePlan);
      viewModel.applyRemoteChange(
        PlanChange(
          id: change.id,
          source: change.source,
          clientName: change.clientName,
          summary: 'Created Upper/Lower 4×',
          before: null,
          after: change.after,
          createdAt: change.createdAt,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: TodayView(viewModel: viewModel)),
      );
      await tester.pump();

      expect(find.byKey(const Key('ai-change-card')), findsOneWidget);
      expect(find.byKey(const Key('ai-change-undo')), findsNothing);
      expect(find.byKey(const Key('ai-change-dismiss')), findsOneWidget);
    });

    testWidgets('sync messages show as a SnackBar once', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: TodayView(viewModel: viewModel)),
      );
      viewModel.showMessage('Plan updated from server');
      await tester.pump();
      await tester.pump();
      expect(find.text('Plan updated from server'), findsOneWidget);
      expect(viewModel.takeMessage(), isNull);
    });
  });
}
