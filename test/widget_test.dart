import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/logger_view.dart';
import 'package:workout_planner/ui/views/today_view.dart';

void main() {
  group('Domain Models & Calculations', () {
    test('Epley e1RM formula calculation', () {
      // e1RM = w * (1 + reps/30)
      // 100 kg * 5 reps = 100 * (1 + 5/30) = 116.666...
      final e1rm5 = DomainCalculations.calculateE1RM(weight: 100.0, reps: 5);
      expect(e1rm5, closeTo(116.67, 0.01));

      // 120 kg * 4 reps = 120 * (1 + 4/30) = 136.0
      final e1rm4 = DomainCalculations.calculateE1RM(weight: 120.0, reps: 4);
      expect(e1rm4, closeTo(136.0, 0.01));

      // 0 reps or 0 weight returns 0.0
      expect(DomainCalculations.calculateE1RM(weight: 0, reps: 5), equals(0.0));
      expect(
        DomainCalculations.calculateE1RM(weight: 100, reps: 0),
        equals(0.0),
      );
    });

    test('WeightUnit conversions', () {
      expect(WeightUnit.kg.toLb(100.0), closeTo(220.46, 0.1));
      expect(WeightUnit.lb.toKg(220.462), closeTo(100.0, 0.1));
    });

    test('Galpin Full Body 3x Seed Plan contains Workouts A, B, C', () {
      final plan = SeedData.createGalpinFullBodyPlan();
      expect(plan.name, 'Full Body 3×');
      expect(plan.workouts.length, 3);
      expect(plan.workouts.map((w) => w.key).toList(), ['A', 'B', 'C']);

      // Workout B has 5 exercises
      final workoutB = plan.workouts[1];
      expect(workoutB.key, 'B');
      expect(workoutB.exercises.length, 5);
      expect(workoutB.exercises.first.name, 'Trap-bar deadlift');
      expect(workoutB.exercises[1].changedByAi, isTrue);
    });
  });

  group('WorkoutViewModel State & Actions', () {
    late WorkoutViewModel viewModel;

    setUp(() {
      viewModel = WorkoutViewModel();
    });

    tearDown(() {
      viewModel.dispose();
    });

    test('Initializes with Galpin plan and Workout B selected', () {
      expect(viewModel.currentPlan, isNotNull);
      expect(viewModel.selectedWorkoutIndex, 1);
      expect(viewModel.selectedWorkout?.key, 'B');
      expect(viewModel.showAiChangeCard, isTrue);
    });

    test('Switch workout updates selectedWorkout', () {
      viewModel.selectWorkout(0);
      expect(viewModel.selectedWorkoutIndex, 0);
      expect(viewModel.selectedWorkout?.key, 'A');

      viewModel.selectWorkout(2);
      expect(viewModel.selectedWorkoutIndex, 2);
      expect(viewModel.selectedWorkout?.key, 'C');
    });

    test('Toggles unit and view mode', () {
      expect(viewModel.preferredUnit, WeightUnit.kg);
      viewModel.toggleWeightUnit();
      expect(viewModel.preferredUnit, WeightUnit.lb);

      expect(viewModel.loggerViewMode, LoggerViewMode.list);
      viewModel.setLoggerViewMode(LoggerViewMode.chips);
      expect(viewModel.loggerViewMode, LoggerViewMode.chips);
      viewModel.setLoggerViewMode(LoggerViewMode.focus);
      expect(viewModel.loggerViewMode, LoggerViewMode.focus);
    });

    test('Undo AI change reverts Close-grip press to Overhead press', () {
      expect(
        viewModel.selectedWorkout!.exercises.any(
          (e) => e.name == 'Close-grip press',
        ),
        isTrue,
      );
      viewModel.undoAiChange();
      expect(
        viewModel.selectedWorkout!.exercises.any(
          (e) => e.name == 'Overhead press',
        ),
        isTrue,
      );
      expect(viewModel.showAiChangeCard, isFalse);
    });

    test('Completing sets updates progress and triggers rest timer', () {
      final workout = viewModel.selectedWorkout!;
      final firstEx = workout.exercises.first;
      final firstSet = firstEx.sets.first;

      expect(firstSet.isCompleted, isFalse);
      viewModel.toggleSetCompleted(exerciseId: firstEx.id, setId: firstSet.id);

      final updatedWorkout = viewModel.selectedWorkout!;
      final updatedSet = updatedWorkout.exercises.first.sets.first;
      expect(updatedSet.isCompleted, isTrue);
      expect(viewModel.isRestRunning, isTrue);
    });
  });

  group('UI Views Widget Tests', () {
    testWidgets(
      'TodayView renders header, workout B title, pills, and exercises',
      (tester) async {
        final viewModel = WorkoutViewModel();

        await tester.pumpWidget(
          MaterialApp(home: TodayView(viewModel: viewModel)),
        );
        await tester.pump();

        // Check header date/week and title
        expect(find.textContaining('WEEK 2 OF 12'), findsOneWidget);
        expect(find.text('WORKOUT B'), findsOneWidget);
        expect(find.text('START WORKOUT B'), findsOneWidget);

        // Check A/B/C switcher
        expect(find.text('A'), findsOneWidget);
        expect(find.text('B · next'), findsOneWidget);
        expect(find.text('C'), findsOneWidget);

        // Check AI change card
        expect(find.text('CLAUDE CHANGED THIS · 2 MIN AGO'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // Check exercise items
        expect(find.text('Trap-bar deadlift'), findsOneWidget);
        expect(find.text('Close-grip press'), findsOneWidget);

        // Tap Undo
        await tester.tap(find.text('Undo'));
        await tester.pump();
        expect(find.text('Overhead press'), findsOneWidget);

        viewModel.dispose();
      },
    );

    testWidgets(
      'LoggerView renders 3-way toggle (LIST, CHIPS, FOCUS) and allows switching',
      (tester) async {
        final viewModel = WorkoutViewModel();

        await tester.pumpWidget(
          MaterialApp(home: LoggerView(viewModel: viewModel)),
        );
        await tester.pump();

        expect(find.text('LIST'), findsOneWidget);
        expect(find.text('CHIPS'), findsOneWidget);
        expect(find.text('FOCUS'), findsOneWidget);

        // In LIST mode, check for set row
        expect(find.text('Trap-bar deadlift'), findsOneWidget);
        expect(find.text('FINISH'), findsOneWidget);

        // Switch to CHIPS mode
        await tester.tap(find.text('CHIPS'));
        await tester.pump();
        expect(viewModel.loggerViewMode, LoggerViewMode.chips);

        // Switch to FOCUS mode
        await tester.tap(find.text('FOCUS'));
        await tester.pump();
        expect(viewModel.loggerViewMode, LoggerViewMode.focus);
        expect(find.text('DONE'), findsOneWidget);

        viewModel.dispose();
      },
    );
  });
}
