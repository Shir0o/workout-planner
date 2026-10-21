import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/plan_detail_view.dart';

/// A plan shaped like the one the Worker's `create_plan` stores.
Plan _aiPlan() {
  return const Plan(
    id: 'ai-plan',
    name: 'Upper/Lower 4×',
    sourceCitation: 'Schoenfeld 2016, training frequency meta-analysis',
    whyFullBody: 'More weekly frequency for each muscle group.',
    currentWeek: 1,
    totalWeeks: 8,
    workouts: [
      Workout(
        id: 'w-u',
        key: 'U',
        title: 'Upper',
        estimatedMinutes: 50,
        exercises: [],
      ),
      Workout(
        id: 'w-l',
        key: 'L',
        title: 'Lower',
        estimatedMinutes: 40,
        exercises: [],
      ),
    ],
  );
}

void main() {
  testWidgets('renders the active plan, not the Galpin template', (
    tester,
  ) async {
    final viewModel = WorkoutViewModel()..adoptServerPlan(_aiPlan());

    await tester.pumpWidget(
      MaterialApp(home: PlanDetailView(viewModel: viewModel)),
    );

    expect(find.text('PLAN · ACTIVE · WEEK 1 OF 8'), findsOneWidget);
    expect(find.text('UPPER/LOWER 4×'), findsOneWidget);
    expect(find.text('2 workouts'), findsOneWidget);
    expect(find.text('~45 min'), findsOneWidget);
    expect(find.text('8 wks'), findsOneWidget);
    expect(
      find.text('Schoenfeld 2016, training frequency meta-analysis'),
      findsOneWidget,
    );
    expect(
      find.text('More weekly frequency for each muscle group.'),
      findsOneWidget,
    );
    expect(find.textContaining('Galpin'), findsNothing);
    expect(find.text('FULL BODY\n3× A WEEK'), findsNothing);

    viewModel.dispose();
  });

  testWidgets('lists the seed plan rationale as numbered points', (
    tester,
  ) async {
    final viewModel = WorkoutViewModel()
      ..adoptServerPlan(SeedData.createGalpinFullBodyPlan());

    await tester.pumpWidget(
      MaterialApp(home: PlanDetailView(viewModel: viewModel)),
    );

    expect(find.text('FULL BODY 3×'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('06'), findsOneWidget);
    expect(find.text('Heavy lifts first'), findsOneWidget);

    viewModel.dispose();
  });

  test('rationalePoints splits on separators and newlines', () {
    expect(PlanDetailView.rationalePoints('a · b\n\nc'), ['A', 'B', 'C']);
    expect(PlanDetailView.rationalePoints('  '), isEmpty);
    expect(PlanDetailView.rationalePoints('3-1-1 tempo'), ['3-1-1 tempo']);
  });

  test('averageMinutes is null without workouts', () {
    expect(PlanDetailView.averageMinutes(_aiPlan()), 45);
    expect(
      PlanDetailView.averageMinutes(_aiPlan().copyWith(workouts: [])),
      isNull,
    );
  });
}
