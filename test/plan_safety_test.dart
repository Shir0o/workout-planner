import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/plans_view.dart';
import 'package:workout_planner/ui/views/workout_editor_view.dart';

const String _seedPlanId = 'galpin-full-body-3x';

Future<LocalStorageService> _storage() async {
  SharedPreferences.setMockInitialValues({});
  return LocalStorageService(await SharedPreferences.getInstance());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Plan safety', () {
    test('new plan archives the current plan and persists both', () async {
      final storage = await _storage();
      final viewModel = WorkoutViewModel(storageService: storage);

      viewModel.startNewPlan();

      expect(viewModel.currentPlan!.name, 'My Plan');
      expect(viewModel.currentPlan!.id, isNot(_seedPlanId));
      expect(viewModel.otherPlans.map((p) => p.id), [_seedPlanId]);
      expect(
        viewModel.otherPlans.single.workouts.any((w) => w.exercises.isNotEmpty),
        isTrue,
      );
      viewModel.dispose();

      final reloaded = WorkoutViewModel(storageService: storage);
      expect(reloaded.currentPlan!.name, 'My Plan');
      expect(reloaded.currentPlan!.id, isNot(_seedPlanId));
      expect(reloaded.otherPlans.map((p) => p.id), [_seedPlanId]);
      reloaded.dispose();
    });

    test('new plan leaves an empty plan out of Other plans', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = LocalStorageService(
        await SharedPreferences.getInstance(),
      );
      final viewModel = WorkoutViewModel(storageService: storage);
      viewModel.completeOnboarding(chosenPlan: SeedData.createBlankPlan());

      viewModel.startNewPlan();

      expect(viewModel.currentPlan!.name, 'My Plan');
      expect(viewModel.otherPlans, isEmpty);
      viewModel.dispose();
    });

    test('blank plans keep distinct ids so activation cannot drop one', () {
      final viewModel = WorkoutViewModel();
      viewModel.startNewPlan();
      final firstBlankId = viewModel.currentPlan!.id;
      viewModel.addExerciseToWorkout(
        workoutId: viewModel.currentPlan!.workouts.single.id,
        name: 'Chest-supported row',
        role: ExerciseRole.hyp,
        setsCount: 3,
        repsCount: 10,
        restSeconds: 90,
      );
      viewModel.startNewPlan();
      final secondBlankId = viewModel.currentPlan!.id;
      expect(secondBlankId, isNot(firstBlankId));

      viewModel.activatePlan(
        viewModel.otherPlans.firstWhere((p) => p.id == firstBlankId),
      );

      expect(viewModel.currentPlan!.id, firstBlankId);
      expect(viewModel.otherPlans.map((p) => p.id), [
        _seedPlanId,
        secondBlankId,
      ]);
      viewModel.dispose();
    });

    test('activating an archived plan swaps it back and persists', () async {
      final storage = await _storage();
      final viewModel = WorkoutViewModel(storageService: storage);
      viewModel.startNewPlan();
      final blank = viewModel.currentPlan!;
      final archived = viewModel.otherPlans.single;

      viewModel.activatePlan(archived);

      expect(viewModel.currentPlan!.id, _seedPlanId);
      expect(viewModel.otherPlans.map((p) => p.id), [blank.id]);
      viewModel.dispose();

      final reloaded = WorkoutViewModel(storageService: storage);
      expect(reloaded.currentPlan!.id, _seedPlanId);
      expect(reloaded.otherPlans.map((p) => p.id), [blank.id]);
      reloaded.dispose();
    });

    test('delete workout persists and refuses the last workout', () async {
      final storage = await _storage();
      final viewModel = WorkoutViewModel(storageService: storage);
      final workoutB = viewModel.currentPlan!.workouts[1];

      expect(viewModel.deleteWorkout(workoutB.id), isTrue);
      expect(
        viewModel.currentPlan!.workouts.any((w) => w.id == workoutB.id),
        isFalse,
      );
      viewModel.dispose();

      final reloaded = WorkoutViewModel(storageService: storage);
      expect(reloaded.currentPlan!.workouts.length, 2);
      expect(
        reloaded.currentPlan!.workouts.any((w) => w.id == workoutB.id),
        isFalse,
      );

      while (reloaded.currentPlan!.workouts.length > 1) {
        reloaded.deleteWorkout(reloaded.currentPlan!.workouts.first.id);
      }
      final lastId = reloaded.currentPlan!.workouts.single.id;

      expect(reloaded.deleteWorkout(lastId), isFalse);
      expect(reloaded.currentPlan!.workouts.length, 1);
      reloaded.dispose();

      final again = WorkoutViewModel(storageService: storage);
      expect(again.currentPlan!.workouts.single.id, lastId);
      again.dispose();
    });
  });

  group('Plan safety UI', () {
    testWidgets('New plan confirms before archiving the active plan', (
      tester,
    ) async {
      final viewModel = WorkoutViewModel();
      await tester.pumpWidget(
        MaterialApp(home: PlansView(viewModel: viewModel)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('plans-new-plan-btn')));
      await tester.pumpAndSettle();

      expect(find.text('NEW PLAN'), findsOneWidget);
      expect(
        find.text(
          'Full Body 3× moves to Other plans. You can switch back from there.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('plans-new-plan-cancel-btn')));
      await tester.pumpAndSettle();
      expect(viewModel.currentPlan!.id, _seedPlanId);
      expect(viewModel.otherPlans, isEmpty);

      await tester.tap(find.byKey(const Key('plans-new-plan-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plans-new-plan-confirm-btn')));
      await tester.pumpAndSettle();

      expect(viewModel.currentPlan!.name, 'My Plan');
      expect(viewModel.otherPlans.single.id, _seedPlanId);
      expect(find.text('OTHER PLANS'), findsOneWidget);
      viewModel.dispose();
    });

    testWidgets('an Other plans row activates that plan', (tester) async {
      final viewModel = WorkoutViewModel();
      viewModel.startNewPlan();
      final blankPlanId = viewModel.currentPlan!.id;
      await tester.pumpWidget(
        MaterialApp(home: PlansView(viewModel: viewModel)),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('other-plan-row-galpin-full-body-3x')),
      );
      await tester.pump();

      expect(viewModel.currentPlan!.id, _seedPlanId);
      expect(viewModel.otherPlans.single.id, blankPlanId);
      expect(find.text('Activated Full Body 3×'), findsOneWidget);
      viewModel.dispose();
    });

    testWidgets('delete workout confirms, removes it and leaves the page', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final viewModel = WorkoutViewModel();
      final workoutB = viewModel.currentPlan!.workouts[1];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => WorkoutEditorView(
                    viewModel: viewModel,
                    workoutId: workoutB.id,
                  ),
                ),
              ),
              child: const Text('Open editor'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('workout-editor-delete-workout-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.text('DELETE WORKOUT'), findsNWidgets(2));

      await tester.tap(find.byKey(const Key('delete-workout-confirm-btn')));
      await tester.pumpAndSettle();

      expect(
        viewModel.currentPlan!.workouts.any((w) => w.id == workoutB.id),
        isFalse,
      );
      expect(find.text('Open editor'), findsOneWidget);
      viewModel.dispose();
    });

    testWidgets('delete workout is disabled on the last workout', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final viewModel = WorkoutViewModel();
      viewModel.completeOnboarding(chosenPlan: SeedData.createBlankPlan());
      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutEditorView(
            viewModel: viewModel,
            workoutId: viewModel.currentPlan!.workouts.single.id,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('A plan needs at least one workout.'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('workout-editor-delete-workout-btn')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('delete-workout-confirm-btn')), findsNothing);
      expect(viewModel.currentPlan!.workouts.length, 1);
      viewModel.dispose();
    });
  });
}
