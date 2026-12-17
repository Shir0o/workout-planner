import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/theme/app_theme.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/add_exercise_bottom_sheet.dart';
import 'package:workout_planner/ui/views/calendar_view.dart';
import 'package:workout_planner/ui/views/connect_ai_view.dart';
import 'package:workout_planner/ui/views/day_log_view.dart';
import 'package:workout_planner/ui/views/logger_view.dart';
import 'package:workout_planner/ui/views/onboarding_view.dart';
import 'package:workout_planner/ui/views/plans_view.dart';
import 'package:workout_planner/ui/views/settings_view.dart';
import 'package:workout_planner/ui/views/share_to_ai_sheet.dart';
import 'package:workout_planner/ui/views/today_view.dart';
import 'package:workout_planner/ui/views/workout_editor_view.dart';

/// A Workout A session logged today (2 sets of back squat, 100 kg x 4).
/// Fixed "now" for date-sensitive tests, so they never depend on the wall
/// clock (a session started 54 minutes before 00:10 lands on yesterday).
final _fixedNow = DateTime(2026, 6, 17, 12, 0);

/// A 54-minute session ending at [now] (defaults to [_fixedNow]).
WorkoutSessionLog _todayLog([DateTime? now]) {
  final start = (now ?? _fixedNow).subtract(const Duration(minutes: 54));
  return WorkoutSessionLog(
    id: 'log-today',
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: start,
    endTime: start.add(const Duration(minutes: 54)),
    durationSeconds: 54 * 60,
    totalVolumeKg: 800,
    totalSets: 2,
    completedSets: List.generate(
      2,
      (i) => CompletedSetLog(
        setId: 'a-sq-$i',
        exerciseId: 'a-sq',
        exerciseName: 'Back squat',
        setNumber: i + 1,
        weight: 100,
        reps: 4,
        unit: WeightUnit.kg,
        completedAt: start,
      ),
    ),
  );
}

/// View model on Workout B whose Overhead press was changed by an AI
/// two minutes ago (delivered through [WorkoutViewModel.applyRemoteChange]).
WorkoutViewModel _viewModelWithAiChange() {
  final viewModel = WorkoutViewModel();
  final plan = SeedData.createGalpinFullBodyPlan();
  final workoutB = plan.workouts[1];
  final exercises = List<Exercise>.from(workoutB.exercises);
  exercises[1] = exercises[1].copyWith(
    name: 'Close-grip press',
    changedByAi: true,
    aiChangeDescription:
        'Overhead press 4×4 → close-grip press 4×4. Same weight, 50 kg.',
  );
  final workouts = List<Workout>.from(plan.workouts)
    ..[1] = workoutB.copyWith(exercises: exercises);
  viewModel.completeOnboarding(chosenPlan: plan);
  viewModel.selectWorkout(1);
  viewModel.applyRemoteChange(
    PlanChange(
      id: 'change-1',
      source: PlanChangeSource.ai,
      clientName: 'Claude',
      summary: 'Overhead press 4×4 → close-grip press 4×4. Same weight, 50 kg.',
      before: plan,
      after: plan.copyWith(workouts: workouts),
      version: 2,
      createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
    ),
  );
  return viewModel;
}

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
      expect(workoutB.exercises[1].changedByAi, isFalse);
    });
  });

  group('WorkoutViewModel State & Actions', () {
    late WorkoutViewModel viewModel;

    setUp(() {
      viewModel = WorkoutViewModel(now: () => _fixedNow);
    });

    tearDown(() {
      viewModel.dispose();
    });

    test('Initializes with Galpin plan and no history or AI card', () {
      expect(viewModel.currentPlan, isNotNull);
      expect(viewModel.selectedWorkoutIndex, 0);
      expect(viewModel.selectedWorkout?.key, 'A');
      expect(viewModel.latestAiChange, isNull);
      expect(viewModel.sessionLogs, isEmpty);
      expect(viewModel.connectedAis, isEmpty);
      expect(viewModel.hasAccount, isFalse);
      expect(viewModel.userEmail, isEmpty);
      expect(viewModel.mcpServerUrl, isEmpty);
      expect(viewModel.sessionDurationSeconds, 0);
    });

    test('Selects the workout after the most recently logged one', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await openSqliteTestStorage();
      await storage.saveWorkoutSessionLog(_todayLog()); // Workout A
      final vm = WorkoutViewModel(storageService: storage);
      expect(vm.selectedWorkout?.key, 'B');
      vm.dispose();
    });

    // Month end, year end, a Monday and a Sunday, plus the earliest clock at
    // which a 54-minute session still started "today" (00:54). Sessions are
    // dated by their start time, so earlier clocks belong to the prior day.
    final historyClocks = <DateTime>[
      DateTime(2026, 12, 16, 0, 54),
      DateTime(2026, 6, 17, 12, 0),
      DateTime(2026, 6, 30, 23, 59),
      DateTime(2026, 12, 31, 23, 59),
      DateTime(2027, 1, 1, 0, 54),
      DateTime(2026, 6, 15, 1, 0), // Monday
      DateTime(2026, 6, 21, 23, 30), // Sunday
    ];
    for (final clock in historyClocks) {
      test('History reads real logs: hint, weekly sets, e1RM, past sessions '
          '($clock)', () async {
        final vm = WorkoutViewModel(now: () => clock);
        vm.setStateForTest(sessionLogs: [_todayLog(clock)]);
        expect(await vm.lastSessionHint('Back squat'), 'last: 100×4');
        expect(await vm.lastSessionHint('Bench press'), isNull);
        expect(vm.weeklySetsByMuscle[MuscleGroup.quads], 2);
        final e1rm = vm.e1rmEntries.single;
        expect(e1rm.exerciseName, 'Back squat');
        expect(e1rm.e1rmKg, closeTo(113.33, 0.01));
        expect((await vm.loadPastSessions()).single.totalSets, 2);
        expect(vm.selectedDaySession?.id, 'log-today');
        vm.dispose();
      });
    }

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

    test('Undo AI change reverts Close-grip press to Overhead press', () async {
      viewModel.dispose();
      viewModel = _viewModelWithAiChange();
      expect(
        viewModel.selectedWorkout!.exercises.any(
          (e) => e.name == 'Close-grip press',
        ),
        isTrue,
      );
      await viewModel.undoChange('change-1');
      expect(
        viewModel.selectedWorkout!.exercises.any(
          (e) => e.name == 'Overhead press',
        ),
        isTrue,
      );
      expect(viewModel.latestAiChange, isNull);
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

    test('Turn 9a: Onboarding state and start options', () {
      expect(viewModel.isOnboardingComplete, isTrue);
      viewModel.resetOnboarding();
      expect(viewModel.isOnboardingComplete, isFalse);

      viewModel.startBlankPlan();
      expect(viewModel.isOnboardingComplete, isTrue);
      expect(viewModel.currentPlan?.name, 'My Plan');
      expect(viewModel.currentPlan?.workouts.first.exercises, isEmpty);

      viewModel.startSuggestedPlan();
      expect(viewModel.isOnboardingComplete, isTrue);
      expect(viewModel.currentPlan?.name, 'Full Body 3×');
    });

    test(
      'Turn 9g: Rename workout, reorder exercises, delete exercise and insert',
      () {
        final workout = viewModel.currentPlan!.workouts[1]; // Workout B
        expect(workout.title, 'Workout B');

        // Rename
        viewModel.renameWorkout(workout.id, 'Pull & Shoulders');
        expect(viewModel.currentPlan!.workouts[1].title, 'Pull & Shoulders');

        // Reorder exercises
        final origFirst = viewModel.currentPlan!.workouts[1].exercises[0].name;
        final origSecond = viewModel.currentPlan!.workouts[1].exercises[1].name;
        viewModel.reorderExercises(workout.id, 0, 2);
        expect(
          viewModel.currentPlan!.workouts[1].exercises[0].name,
          origSecond,
        );
        expect(viewModel.currentPlan!.workouts[1].exercises[1].name, origFirst);

        // Delete exercise
        final exToDelete = viewModel.currentPlan!.workouts[1].exercises.first;
        final countBefore = viewModel.currentPlan!.workouts[1].exercises.length;
        viewModel.deleteExercise(workout.id, exToDelete.id);
        expect(
          viewModel.currentPlan!.workouts[1].exercises.length,
          countBefore - 1,
        );
        expect(
          viewModel.currentPlan!.workouts[1].exercises.any(
            (e) => e.id == exToDelete.id,
          ),
          isFalse,
        );

        // Insert exercise (Undo delete)
        viewModel.insertExercise(workout.id, 0, exToDelete);
        expect(
          viewModel.currentPlan!.workouts[1].exercises.length,
          countBefore,
        );
        expect(
          viewModel.currentPlan!.workouts[1].exercises.first.id,
          exToDelete.id,
        );
      },
    );

    test('Turn 9h: Add exercise to workout with role and defaults', () {
      final workout = viewModel.currentPlan!.workouts.first; // Workout A
      final initialCount = workout.exercises.length;

      viewModel.addExerciseToWorkout(
        workoutId: workout.id,
        name: 'Face pull',
        role: ExerciseRole.hyp,
        setsCount: 3,
        repsCount: 15,
        restSeconds: 90,
      );

      final updatedWorkout = viewModel.currentPlan!.workouts.first;
      expect(updatedWorkout.exercises.length, initialCount + 1);
      final added = updatedWorkout.exercises.last;
      expect(added.name, 'Face pull');
      expect(added.role, ExerciseRole.hyp);
      expect(added.sets.length, 3);
      expect(added.sets.first.targetReps, 15);
      expect(added.restTargetSeconds, 90);
    });
  });

  group('UI Views Widget Tests', () {
    testWidgets(
      'TodayView renders header, workout B title, pills, and exercises',
      (tester) async {
        final viewModel = _viewModelWithAiChange();

        await tester.pumpWidget(
          MaterialApp(home: TodayView(viewModel: viewModel)),
        );
        await tester.pump();

        // Check header date/week and title
        final today = DateFormat('EEE d MMM').format(DateTime.now());
        expect(
          find.text('${today.toUpperCase()} · WEEK 1 OF 12'),
          findsOneWidget,
        );
        expect(find.textContaining('WED 30 SEP'), findsNothing);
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

        expect(
          find.text(
            'Overhead press 4×4 → close-grip press 4×4. Same weight, 50 kg.',
          ),
          findsOneWidget,
        );

        // Tap Undo
        await tester.tap(find.byKey(const Key('ai-change-undo')));
        await tester.pump();
        expect(find.text('Overhead press'), findsOneWidget);
        expect(find.byKey(const Key('ai-change-card')), findsNothing);

        viewModel.dispose();
      },
    );

    testWidgets(
      'LoggerView renders 3-way toggle (LIST, CHIPS, FOCUS) and allows switching',
      (tester) async {
        final viewModel = WorkoutViewModel();
        viewModel.selectWorkout(1);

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

    testWidgets(
      'TodayView navigation: gear icon opens SettingsView and back returns',
      (tester) async {
        final viewModel = WorkoutViewModel();

        await tester.pumpWidget(
          MaterialApp(home: TodayView(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('today-settings-button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('today-settings-button')));
        await tester.pumpAndSettle();

        expect(find.text('SETTINGS'), findsOneWidget);
        expect(find.text('Connect AI'), findsOneWidget);
        expect(find.text('Calendar'), findsOneWidget);
        // Business entries are hidden in the MVP
        expect(find.text('Subscription'), findsNothing);
        expect(find.text('Clients'), findsNothing);

        // Tap back to Today
        await tester.tap(find.byKey(const Key('settings-back-today')));
        await tester.pumpAndSettle();

        expect(find.text('WORKOUT A'), findsOneWidget);
        viewModel.dispose();
      },
    );

    testWidgets(
      'SettingsView: displays preferences and nav options, allows cycling preferences',
      (tester) async {
        final viewModel = WorkoutViewModel();

        await tester.pumpWidget(
          MaterialApp(home: SettingsView(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(find.text('SETTINGS'), findsOneWidget);
        expect(find.text('Units'), findsOneWidget);
        expect(find.text('kg'), findsOneWidget);

        // Toggle units
        await tester.ensureVisible(find.byKey(const Key('pref-units-row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pref-units-row')));
        await tester.pump();
        expect(viewModel.preferredUnit, WeightUnit.lb);
        expect(find.text('lb'), findsOneWidget);

        // Cycle logger view
        await tester.ensureVisible(
          find.byKey(const Key('pref-logger-view-row')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pref-logger-view-row')));
        await tester.pump();
        expect(viewModel.loggerViewMode, LoggerViewMode.chips);

        // Cycle progression reminder
        await tester.ensureVisible(
          find.byKey(const Key('pref-progression-row')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pref-progression-row')));
        await tester.pump();
        expect(viewModel.progressionReminder, 'every 1 wk');

        // Toggle coaching tips
        await tester.ensureVisible(
          find.byKey(const Key('coaching-tips-switch')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('coaching-tips-switch')));
        await tester.pump();
        expect(viewModel.coachingTipsEnabled, isFalse);

        viewModel.dispose();
      },
    );

    testWidgets(
      'ConnectAiView: lists connected AIs with write toggle and revoke',
      (tester) async {
        final viewModel = WorkoutViewModel();
        viewModel.setStateForTest(
          hasAccount: true,
          mcpTokenMasked: 'https://api.test/mcp/wp_••••••••3a9c',
          connectedAis: SeedData.createSeedConnectedAis(),
        );

        await tester.pumpWidget(
          MaterialApp(home: ConnectAiView(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(find.text('CONNECT AI'), findsOneWidget);
        expect(find.byKey(const Key('copy-server-url-btn')), findsNothing);
        expect(
          find.text('https://api.test/mcp/wp_••••••••3a9c'),
          findsOneWidget,
        );
        expect(find.text('Claude'), findsOneWidget);
        expect(find.text('ChatGPT'), findsOneWidget);

        // Read is always on; only write toggles
        final claude = viewModel.connectedAis.first;
        await tester.ensureVisible(
          find.byKey(const Key('ai-claude-read-toggle')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ai-claude-read-toggle')));
        await tester.pump();
        expect(viewModel.connectedAis.first.canRead, isTrue);
        await tester.ensureVisible(
          find.byKey(const Key('ai-claude-write-toggle')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ai-claude-write-toggle')));
        await tester.pump();
        expect(viewModel.connectedAis.first.canWrite, !claude.canWrite);

        // Revoke ChatGPT
        expect(viewModel.connectedAis.length, 2);
        await tester.ensureVisible(
          find.byKey(const Key('ai-chatgpt-revoke-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ai-chatgpt-revoke-btn')));
        await tester.pump();
        expect(viewModel.connectedAis.length, 1);
        expect(find.text('ChatGPT'), findsNothing);

        viewModel.dispose();
      },
    );

    testWidgets(
      'ConnectAiView: without a server shows "Server not configured"',
      (tester) async {
        final viewModel = WorkoutViewModel();

        await tester.pumpWidget(
          MaterialApp(home: ConnectAiView(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('connect-ai-server-not-configured')),
          findsOneWidget,
        );
        expect(find.text('Server not configured'), findsOneWidget);
        expect(find.byKey(const Key('connect-ai-connect-btn')), findsNothing);
        expect(find.byKey(const Key('copy-server-url-btn')), findsNothing);
        expect(find.byKey(const Key('connect-ai-empty-state')), findsOneWidget);
        expect(find.text('CONNECTED · 0'), findsOneWidget);

        viewModel.dispose();
      },
    );

    testWidgets(
      'CalendarView: displays month grid, badges, and day preview card',
      (tester) async {
        final viewModel = WorkoutViewModel(now: () => _fixedNow);
        viewModel.setStateForTest(sessionLogs: [_todayLog()]);
        final today = _fixedNow;
        final thisMonth = DateFormat('MMMM').format(today).toUpperCase();
        final nextMonth = DateFormat('MMMM')
            .format(DateTime(today.year, today.month + 1, 1))
            .toUpperCase();

        await tester.pumpWidget(
          MaterialApp(home: CalendarView(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(find.text(thisMonth), findsOneWidget);
        expect(find.text('CALENDAR'), findsNothing); // Title is month name

        // Today is selected and its logged session shows in the preview card
        expect(
          find.text(DateFormat('EEE d MMM').format(today).toUpperCase()),
          findsOneWidget,
        );
        expect(find.text('Workout A · 54 min'), findsOneWidget);

        // Tap next month
        await tester.tap(find.byKey(const Key('calendar-next-month')));
        await tester.pump();
        expect(find.text(nextMonth), findsOneWidget);

        // Tap previous month back
        await tester.tap(find.byKey(const Key('calendar-prev-month')));
        await tester.pump();
        expect(find.text(thisMonth), findsOneWidget);

        viewModel.dispose();
      },
    );

    testWidgets('CalendarView: today highlight follows the injected clock', (
      tester,
    ) async {
      final fixedNow = DateTime(2026, 6, 17, 12, 0);
      final viewModel = WorkoutViewModel(now: () => fixedNow);
      // Select yesterday so today renders in its unselected highlight state.
      viewModel.selectCalendarDate(DateTime(2026, 6, 16));

      await tester.pumpWidget(
        MaterialApp(home: CalendarView(viewModel: viewModel)),
      );
      await tester.pumpAndSettle();

      Border? borderOf(int day) {
        final container = tester.widget<Container>(
          find.descendant(
            of: find.byKey(Key('calendar-day-$day')),
            matching: find.byType(Container),
          ),
        );
        final decoration = container.decoration as BoxDecoration?;
        return decoration?.border as Border?;
      }

      expect(borderOf(17)?.top.color, AppColors.textMuted);
      expect(borderOf(18), isNull);

      viewModel.dispose();
    });

    testWidgets('DayLogView: displays workout log details and edits set', (
      tester,
    ) async {
      final viewModel = WorkoutViewModel();
      viewModel.setStateForTest(sessionLogs: [_todayLog()]);
      final session = (await viewModel.loadPastSessions()).firstWhere(
        (s) => s.id == 'log-today',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DayLogView(viewModel: viewModel, session: session),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('WORKOUT A'), findsOneWidget);
      expect(find.text('Back squat'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);

      // Switch to Edit mode
      await tester.tap(find.byKey(const Key('day-log-edit-toggle')));
      await tester.pump();
      expect(find.text('Done'), findsOneWidget);

      // Tap a set chip in edit mode to open editor dialog
      final setChipFinder = find.byKey(const Key('day-log-set-a-sq-0'));
      expect(setChipFinder, findsOneWidget);
      await tester.tap(setChipFinder);
      await tester.pumpAndSettle();

      expect(find.text('Edit Set 1'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);

      // Save
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Set 1'), findsNothing);

      // The edit is written back to the real session log
      expect(viewModel.sessionLogs.single.completedSets.first.reps, 4);
      expect(viewModel.sessionLogs.single.totalSets, 2);

      viewModel.dispose();
    });

    testWidgets('DayLogView: shows and edits history in lb, stores kg', (
      tester,
    ) async {
      final viewModel = WorkoutViewModel();
      viewModel.setWeightUnit(WeightUnit.lb);
      viewModel.setStateForTest(sessionLogs: [_todayLog()]);
      final session = (await viewModel.loadPastSessions()).firstWhere(
        (s) => s.id == 'log-today',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DayLogView(viewModel: viewModel, session: session),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('220.5×4'), findsNWidgets(2));
      expect(find.text('1,764 lb'), findsOneWidget);

      await tester.tap(find.byKey(const Key('day-log-edit-toggle')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('day-log-set-a-sq-0')));
      await tester.pumpAndSettle();

      final weightField = tester.widget<TextField>(
        find.byType(TextField).first,
      );
      expect(weightField.controller!.text, '220.5');

      await tester.enterText(find.byType(TextField).first, '225');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        viewModel.sessionLogs.single.completedSets.first.weight,
        closeTo(102.06, 0.01),
      );
      expect(find.text('225×4'), findsOneWidget);

      viewModel.dispose();
    });

    testWidgets('DayLogView: deletes a session after confirmation', (
      tester,
    ) async {
      final viewModel = WorkoutViewModel();
      viewModel.setStateForTest(sessionLogs: [_todayLog()]);
      final session = (await viewModel.loadPastSessions()).first;
      var deleted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: DayLogView(
            viewModel: viewModel,
            session: session,
            onDelete: () => deleted = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('day-log-edit-toggle')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('day-log-delete-btn')));
      await tester.pumpAndSettle();

      expect(find.text('DELETE SESSION?'), findsOneWidget);
      expect(deleted, isFalse);

      await tester.tap(find.byKey(const Key('day-log-delete-confirm')));
      await tester.pumpAndSettle();

      expect(deleted, isTrue);
      viewModel.dispose();
    });

    testWidgets(
      'OnboardingView: renders title, units toggle, and handles start suggested plan',
      (tester) async {
        final viewModel = WorkoutViewModel();
        viewModel.resetOnboarding();

        await tester.pumpWidget(
          MaterialApp(home: OnboardingView(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(find.text('WORKOUT PLANNER'), findsOneWidget);
        expect(find.textContaining('LOG LIFTS.'), findsOneWidget);
        expect(find.text('START SUGGESTED PLAN'), findsOneWidget);
        expect(find.text('CONNECT YOUR AI'), findsOneWidget);
        expect(find.text('Start blank'), findsOneWidget);

        // Toggle unit to lb
        await tester.tap(find.byKey(const Key('onboarding-unit-lb')));
        await tester.pump();
        expect(viewModel.preferredUnit, WeightUnit.lb);

        // Tap Start suggested plan
        await tester.tap(
          find.byKey(const Key('onboarding-start-suggested-btn')),
        );
        await tester.pump();
        expect(viewModel.isOnboardingComplete, isTrue);

        viewModel.dispose();
      },
    );

    testWidgets(
      'PlansView: displays active plan, other plans, and navigates to editor',
      (tester) async {
        final viewModel = WorkoutViewModel();
        viewModel.setStateForTest(otherPlans: SeedData.createSeedOtherPlans());

        await tester.pumpWidget(
          MaterialApp(home: PlansView(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(find.text('PLANS'), findsOneWidget);
        expect(find.text('FULL BODY 3×'), findsOneWidget);
        expect(find.text('+ Workout'), findsOneWidget);
        expect(find.text('Share to AI'), findsOneWidget);
        expect(find.text('Upper/Lower 4×'), findsOneWidget);
        expect(find.text('Hotel gym'), findsOneWidget);

        // Add workout
        final workoutsCount = viewModel.currentPlan!.workouts.length;
        await tester.tap(find.byKey(const Key('plan-add-workout-btn')));
        await tester.pump();
        expect(viewModel.currentPlan!.workouts.length, workoutsCount + 1);

        viewModel.dispose();
      },
    );

    testWidgets(
      'WorkoutEditorView: displays exercises, allows rename dialog, and tip dismissal',
      (tester) async {
        final viewModel = WorkoutViewModel();
        final workout = viewModel.currentPlan!.workouts[1]; // Workout B

        await tester.pumpWidget(
          MaterialApp(
            home: WorkoutEditorView(
              viewModel: viewModel,
              workoutId: workout.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('WORKOUT B'), findsOneWidget);
        expect(find.text('Trap-bar deadlift'), findsOneWidget);
        expect(find.text('+ ADD EXERCISE'), findsOneWidget);

        // Rename dialog
        await tester.tap(find.byKey(const Key('workout-editor-rename-row')));
        await tester.pumpAndSettle();

        expect(find.text('RENAME WORKOUT'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('rename-workout-input')),
          'Workout Beta',
        );
        await tester.tap(find.byKey(const Key('rename-workout-save-btn')));
        await tester.pumpAndSettle();

        expect(find.text('WORKOUT BETA'), findsOneWidget);

        viewModel.dispose();
      },
    );

    testWidgets(
      'AddExerciseBottomSheet: allows entering name, changing role, adjusting steppers, and adding',
      (tester) async {
        final viewModel = WorkoutViewModel();
        final workout = viewModel.currentPlan!.workouts.first; // Workout A
        final initialCount = workout.exercises.length;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () {
                      AddExerciseBottomSheet.show(
                        context,
                        viewModel: viewModel,
                        workoutId: workout.id,
                        workoutTitle: workout.title,
                      );
                    },
                    child: const Text('Open Sheet'),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        expect(find.text('NEW EXERCISE'), findsOneWidget);
        expect(find.text('STR'), findsOneWidget);
        expect(find.text('HYP'), findsOneWidget);
        expect(find.text('ROT'), findsOneWidget);
        expect(find.text('WU'), findsOneWidget);

        // Tap STR role
        await tester.tap(find.byKey(const Key('role-selector-STR')));
        await tester.pump();
        expect(find.text('3:00'), findsOneWidget);

        // Enter name
        await tester.enterText(
          find.byKey(const Key('add-exercise-name-input')),
          'Barbell Shrug',
        );

        // Tap submit
        await tester.ensureVisible(
          find.byKey(const Key('add-exercise-submit-btn')),
        );
        await tester.tap(find.byKey(const Key('add-exercise-submit-btn')));
        await tester.pumpAndSettle();

        expect(
          viewModel.currentPlan!.workouts.first.exercises.length,
          initialCount + 1,
        );
        expect(
          viewModel.currentPlan!.workouts.first.exercises.last.name,
          'Barbell Shrug',
        );

        viewModel.dispose();
      },
    );

    testWidgets(
      'ShareToAiSheet: renders prompt, suggestions, and copy action',
      (tester) async {
        final viewModel = WorkoutViewModel();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () {
                      ShareToAiSheet.show(context, viewModel: viewModel);
                    },
                    child: const Text('Open Share'),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Share'));
        await tester.pumpAndSettle();

        expect(find.text('SHARE TO AI'), findsOneWidget);
        expect(find.text('Review progress'), findsOneWidget);
        expect(find.text('Make it 45 min'), findsOneWidget);
        expect(find.text('Claude'), findsOneWidget);
        expect(find.text('COPY QUESTION'), findsOneWidget);

        // Tap copy
        await tester.tap(find.byKey(const Key('share-client-Copy')));
        await tester.pump();

        // Submit
        await tester.tap(find.byKey(const Key('share-to-ai-action-btn')));
        await tester.pumpAndSettle();

        viewModel.dispose();
      },
    );
  });
}
