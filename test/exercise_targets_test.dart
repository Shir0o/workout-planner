import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/add_exercise_bottom_sheet.dart';
import 'package:workout_planner/ui/views/workout_editor_view.dart';

Future<LocalStorageService> _storage() async {
  SharedPreferences.setMockInitialValues({});
  return LocalStorageService(await SharedPreferences.getInstance());
}

void _usePhoneWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openNewExerciseSheet(
  WidgetTester tester,
  WorkoutViewModel viewModel,
  Workout workout,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => AddExerciseBottomSheet.show(
              context,
              viewModel: viewModel,
              workoutId: workout.id,
              workoutTitle: workout.title,
            ),
            child: const Text('Open sheet'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open sheet'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Exercise targets', () {
    test('add stores the target weight in kg on every set', () {
      final viewModel = WorkoutViewModel();
      final workout = viewModel.currentPlan!.workouts.first;

      viewModel.addExerciseToWorkout(
        workoutId: workout.id,
        name: 'Hack squat',
        role: ExerciseRole.str,
        setsCount: 3,
        repsCount: 8,
        restSeconds: 120,
        weightKg: 90,
      );

      final added = viewModel.currentPlan!.workouts.first.exercises.last;
      expect(added.name, 'Hack squat');
      expect(added.role, ExerciseRole.str);
      expect(added.sets.map((s) => s.targetWeight), [90.0, 90.0, 90.0]);
      expect(added.sets.map((s) => s.unit), everyElement(WeightUnit.kg));
      expect(added.sets.map((s) => s.targetReps), [8, 8, 8]);
      expect(added.restTargetSeconds, 120);
      expect(added.meta, '3×8 · 90 kg');
      viewModel.dispose();
    });

    test('edit persists every target after a view-model reload', () async {
      final storage = await _storage();
      final viewModel = WorkoutViewModel(storageService: storage);
      final workoutId = viewModel.currentPlan!.workouts.first.id;
      viewModel.addExerciseToWorkout(
        workoutId: workoutId,
        name: 'Face pull',
        role: ExerciseRole.hyp,
        setsCount: 3,
        repsCount: 15,
        restSeconds: 90,
      );
      final added = viewModel.currentPlan!.workouts.first.exercises.last;

      viewModel.updateExercise(
        workoutId: workoutId,
        exerciseId: added.id,
        draft: const ExerciseDraft(
          name: 'Hack squat',
          role: ExerciseRole.str,
          sets: 4,
          reps: 6,
          weightKg: 92.5,
          restSeconds: 150,
        ),
      );

      final edited = viewModel.currentPlan!.workouts.first.exercises.last;
      expect(edited.name, 'Hack squat');
      expect(edited.role, ExerciseRole.str);
      expect(edited.meta, '4×6 · 92.5 kg');
      expect(edited.restTargetSeconds, 150);
      expect(edited.canProgress, isFalse);
      expect(edited.sets.length, 4);
      expect(edited.sets.map((s) => s.targetReps), [6, 6, 6, 6]);
      expect(edited.sets.map((s) => s.targetWeight), [92.5, 92.5, 92.5, 92.5]);
      expect(edited.sets.map((s) => s.unit), everyElement(WeightUnit.kg));
      viewModel.dispose();

      final reloaded = WorkoutViewModel(storageService: storage);
      final persisted = reloaded.currentPlan!.workouts.first.exercises
          .firstWhere((e) => e.id == added.id);
      expect(persisted.name, 'Hack squat');
      expect(persisted.role, ExerciseRole.str);
      expect(persisted.meta, '4×6 · 92.5 kg');
      expect(persisted.restTargetSeconds, 150);
      expect(persisted.canProgress, isFalse);
      expect(persisted.sets.map((s) => s.targetWeight), [
        92.5,
        92.5,
        92.5,
        92.5,
      ]);
      reloaded.dispose();
    });

    test('set ids stay stable for retained sets when the count changes', () {
      final viewModel = WorkoutViewModel();
      final workout = viewModel.currentPlan!.workouts.first;
      final exercise = workout.exercises.first;
      final originalIds = exercise.sets.map((s) => s.id).toList();

      viewModel.updateExercise(
        workoutId: workout.id,
        exerciseId: exercise.id,
        draft: ExerciseDraft(
          name: exercise.name,
          role: exercise.role,
          sets: 2,
          reps: 4,
          weightKg: 100,
          restSeconds: 180,
        ),
      );

      var updated = viewModel.currentPlan!.workouts.first.exercises.first;
      expect(updated.sets.map((s) => s.id), originalIds.take(2));
      expect(updated.sets.map((s) => s.setNumber), [1, 2]);

      viewModel.updateExercise(
        workoutId: workout.id,
        exerciseId: exercise.id,
        draft: ExerciseDraft(
          name: exercise.name,
          role: exercise.role,
          sets: 4,
          reps: 4,
          weightKg: 100,
          restSeconds: 180,
        ),
      );

      updated = viewModel.currentPlan!.workouts.first.exercises.first;
      expect(updated.sets.take(2).map((s) => s.id), originalIds.take(2));
      expect(updated.sets.length, 4);
      expect(updated.sets.map((s) => s.id).toSet().length, 4);
      viewModel.dispose();
    });

    test('edit clears actuals and completion on every set', () {
      final viewModel = WorkoutViewModel();
      final workout = viewModel.currentPlan!.workouts.first;
      final exercise = workout.exercises.first;
      viewModel.updateSetDetails(
        exerciseId: exercise.id,
        setId: exercise.sets.first.id,
        weight: 105,
        reps: 5,
        markCompleted: true,
      );
      expect(
        viewModel
            .currentPlan!
            .workouts
            .first
            .exercises
            .first
            .sets
            .first
            .isCompleted,
        isTrue,
      );

      viewModel.updateExercise(
        workoutId: workout.id,
        exerciseId: exercise.id,
        draft: ExerciseDraft(
          name: exercise.name,
          role: exercise.role,
          sets: 4,
          reps: 4,
          weightKg: 100,
          restSeconds: 180,
        ),
      );

      final updated = viewModel.currentPlan!.workouts.first.exercises.first;
      expect(updated.sets.every((s) => !s.isCompleted), isTrue);
      expect(updated.sets.every((s) => s.actualWeight == null), isTrue);
      expect(updated.sets.every((s) => s.actualReps == null), isTrue);
      viewModel.dispose();
    });

    testWidgets('new exercise sheet saves the typed weight in kg', (
      tester,
    ) async {
      _usePhoneWindow(tester);
      final viewModel = WorkoutViewModel();
      final workout = viewModel.currentPlan!.workouts.first;

      await _openNewExerciseSheet(tester, viewModel, workout);

      expect(find.text('NEW EXERCISE'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('add-exercise-name-input')),
        'Hack squat',
      );
      await tester.enterText(
        find.byKey(const Key('exercise-weight-input')),
        '100',
      );
      await tester.tap(find.byKey(const Key('add-exercise-submit-btn')));
      await tester.pumpAndSettle();

      final added = viewModel.currentPlan!.workouts.first.exercises.last;
      expect(added.name, 'Hack squat');
      expect(added.sets.map((s) => s.targetWeight), [100.0, 100.0, 100.0]);
      expect(added.sets.map((s) => s.unit), everyElement(WeightUnit.kg));
      viewModel.dispose();
    });

    testWidgets('submit stays disabled while the name is empty', (
      tester,
    ) async {
      _usePhoneWindow(tester);
      final viewModel = WorkoutViewModel();
      final workout = viewModel.currentPlan!.workouts.first;
      final initialCount = workout.exercises.length;
      await _openNewExerciseSheet(tester, viewModel, workout);

      await tester.enterText(
        find.byKey(const Key('add-exercise-name-input')),
        '   ',
      );
      await tester.tap(find.byKey(const Key('add-exercise-submit-btn')));
      await tester.pumpAndSettle();

      expect(find.text('NEW EXERCISE'), findsOneWidget);
      expect(
        viewModel.currentPlan!.workouts.first.exercises.length,
        initialCount,
      );
      viewModel.dispose();
    });

    testWidgets('lb input converts to kg on submit', (tester) async {
      _usePhoneWindow(tester);
      final viewModel = WorkoutViewModel();
      viewModel.setWeightUnit(WeightUnit.lb);
      final workout = viewModel.currentPlan!.workouts.first;

      await _openNewExerciseSheet(tester, viewModel, workout);

      await tester.enterText(
        find.byKey(const Key('exercise-weight-input')),
        '225',
      );
      await tester.tap(find.byKey(const Key('add-exercise-submit-btn')));
      await tester.pumpAndSettle();

      final added = viewModel.currentPlan!.workouts.first.exercises.last;
      expect(added.sets.first.targetWeight, closeTo(102.06, 0.01));
      expect(added.sets.first.unit, WeightUnit.kg);
      expect(added.meta, '3×15 · 225 lb');
      viewModel.dispose();
    });

    testWidgets('tapping an exercise opens edit mode and saves the target', (
      tester,
    ) async {
      _usePhoneWindow(tester);
      final viewModel = WorkoutViewModel();
      final workout = viewModel.currentPlan!.workouts.first;

      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutEditorView(viewModel: viewModel, workoutId: workout.id),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Back squat'));
      await tester.pumpAndSettle();

      expect(find.text('EDIT EXERCISE'), findsOneWidget);
      expect(find.text('SAVE CHANGES'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('exercise-weight-input')),
        '110',
      );
      await tester.tap(find.byKey(const Key('add-exercise-submit-btn')));
      await tester.pumpAndSettle();

      final updated = viewModel.currentPlan!.workouts.first.exercises.first;
      expect(updated.sets.map((s) => s.targetWeight), [
        110.0,
        110.0,
        110.0,
        110.0,
      ]);
      expect(updated.meta, '4×4 · 110 kg');
      expect(updated.canProgress, isFalse);
      viewModel.dispose();
    });
  });
}
