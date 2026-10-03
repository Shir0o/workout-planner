import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/progress_sheet.dart';
import 'package:workout_planner/ui/views/swap_guardrail_sheet.dart';
import 'package:workout_planner/ui/views/short_on_time_view.dart';
import 'package:workout_planner/ui/views/notifications_view.dart';
import 'package:workout_planner/ui/views/progress_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalStorageService storageService;
  late WorkoutViewModel viewModel;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    storageService = LocalStorageService(prefs);
    viewModel = WorkoutViewModel(storageService: storageService);
    // Select Workout A (index 0) for these tests
    viewModel.selectWorkout(0);
  });

  tearDown(() {
    viewModel.finishWorkout();
    viewModel.dispose();
  });

  group('Turn 4c: Plate Rounding & Progression Calculations', () {
    test('Nearest plate rounding in kg (step 2.5)', () {
      expect(
        DomainCalculations.roundToNearestPlate(101.2, unit: WeightUnit.kg),
        100.0,
      );
      expect(
        DomainCalculations.roundToNearestPlate(101.3, unit: WeightUnit.kg),
        102.5,
      );
      expect(
        DomainCalculations.roundToNearestPlate(100.1, unit: WeightUnit.kg),
        100.0,
      );
      expect(
        DomainCalculations.roundToNearestPlate(101.5, unit: WeightUnit.kg),
        102.5,
      );
      expect(
        DomainCalculations.roundToNearestPlate(103.8, unit: WeightUnit.kg),
        105.0,
      );
    });

    test('Nearest plate rounding in lb (step 5.0)', () {
      expect(
        DomainCalculations.roundToNearestPlate(221.0, unit: WeightUnit.lb),
        220.0,
      );
      expect(
        DomainCalculations.roundToNearestPlate(223.0, unit: WeightUnit.lb),
        225.0,
      );
      expect(
        DomainCalculations.roundToNearestPlate(227.4, unit: WeightUnit.lb),
        225.0,
      );
      expect(
        DomainCalculations.roundToNearestPlate(228.0, unit: WeightUnit.lb),
        230.0,
      );
    });

    test(
      'calculateProgressionWeight with percentage overload and rounding',
      () {
        // 100kg + 3% = 103kg -> nearest 2.5 is 102.5
        expect(
          DomainCalculations.calculateProgressionWeight(
            baseWeight: 100.0,
            percentIncrease: 3,
            unit: WeightUnit.kg,
          ),
          102.5,
        );
        // 100kg + 4% = 104kg -> nearest 2.5 is 105.0
        expect(
          DomainCalculations.calculateProgressionWeight(
            baseWeight: 100.0,
            percentIncrease: 4,
            unit: WeightUnit.kg,
          ),
          105.0,
        );
        // 100kg + 5% = 105kg -> 105.0
        expect(
          DomainCalculations.calculateProgressionWeight(
            baseWeight: 100.0,
            percentIncrease: 5,
            unit: WeightUnit.kg,
          ),
          105.0,
        );
        // 100kg + 10% = 110kg -> 110.0
        expect(
          DomainCalculations.calculateProgressionWeight(
            baseWeight: 100.0,
            percentIncrease: 10,
            unit: WeightUnit.kg,
          ),
          110.0,
        );
      },
    );
  });

  group('Turn 4e: Short on Time Mode Logic', () {
    test('createShortOnTimeWorkout halves STR sets, keeps 60s rest for HYP, skips ROT', () {
      final workoutA = viewModel.currentPlan!.workouts.firstWhere(
        (w) => w.id == 'workout-a',
      );
      final shortWorkout = viewModel.createShortOnTimeWorkout(workoutA);

      expect(shortWorkout.estimatedMinutes, 30);
      expect(shortWorkout.title, contains('Short'));

      // Check strength exercises (e.g. Back squat)
      final squat = shortWorkout.exercises.firstWhere(
        (e) => e.name.contains('squat'),
      );
      expect(
        squat.sets.length,
        (workoutA.exercises
                    .firstWhere((e) => e.name.contains('squat'))
                    .sets
                    .length /
                2)
            .ceil(),
      );

      // Check hypertrophy exercises (restTargetSeconds set to 60)
      final hypExercises = shortWorkout.exercises.where(
        (e) => e.role == ExerciseRole.hyp,
      );
      for (final ex in hypExercises) {
        expect(ex.restTargetSeconds, 60);
      }

      // Check that rotation exercises are skipped
      final rotInShort = shortWorkout.exercises.where(
        (e) => e.role == ExerciseRole.rot,
      );
      expect(rotInShort.isEmpty, isTrue);
    });

    test('viewModel startShortOnTimeWorkout and exitShortOnTimeMode', () {
      viewModel.startShortOnTimeWorkout();

      expect(viewModel.isShortOnTimeMode, isTrue);
      expect(viewModel.selectedWorkout, isNotNull);
      expect(viewModel.selectedWorkout!.estimatedMinutes, 30);

      viewModel.exitShortOnTimeMode();
      expect(viewModel.isShortOnTimeMode, isFalse);
    });
  });

  group('Turn 4b & 4c & 4e UI Widget Tests', () {
    testWidgets(
      'SwapGuardrailSheet renders variations, coaching tip, and handles variation selection',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final benchPress = viewModel.currentPlan!.workouts
            .firstWhere((w) => w.id == 'workout-a')
            .exercises
            .firstWhere((e) => e.name.contains('Bench'));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SwapGuardrailSheet(
                  viewModel: viewModel,
                  exercise: benchPress,
                  workoutTitle: 'Workout A',
                  exerciseIndex: 2,
                ),
              ),
            ),
          ),
        );

        // Verify header and coaching card
        expect(find.text(benchPress.name), findsOneWidget);
        expect(find.text('COACHING TIP'), findsOneWidget);
        expect(
          find.textContaining('takes about 3 weeks to learn it properly'),
          findsOneWidget,
        );

        // Verify variations chips
        expect(find.text('Close grip'), findsOneWidget);
        expect(find.text('Paused reps'), findsOneWidget);

        // Select a variation
        await tester.tap(find.text('Close grip'));
        await tester.pumpAndSettle();

        expect(find.text('USE CLOSE GRIP'), findsOneWidget);

        // Tap USE CLOSE GRIP
        await tester.tap(find.text('USE CLOSE GRIP'));
        await tester.pumpAndSettle();

        // Check that exercise was swapped
        final updatedBench = viewModel.selectedWorkout!.exercises.firstWhere(
          (e) => e.id == benchPress.id,
        );
        expect(updatedBench.name, 'Close grip');
      },
    );

    testWidgets(
      'ProgressSheet displays 3-5% rule, lets user select custom +10% with warning, and updates weight',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final squat = viewModel.currentPlan!.workouts
            .firstWhere((w) => w.id == 'workout-a')
            .exercises
            .firstWhere((e) => e.name.contains('squat'));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProgressSheet(viewModel: viewModel, exercise: squat),
              ),
            ),
          ),
        );

        expect(
          find.text('PROGRESS ${squat.name.toUpperCase()}'),
          findsOneWidget,
        );
        expect(find.text('WEIGHT'), findsOneWidget);
        expect(find.text('REPS'), findsOneWidget);
        expect(find.text('SETS'), findsOneWidget);
        expect(find.text('NOW'), findsOneWidget);
        expect(find.textContaining('NEW ·'), findsOneWidget);
        expect(find.text('+3%'), findsOneWidget);
        expect(find.text('+4%'), findsOneWidget);
        expect(find.text('+5%'), findsOneWidget);
        expect(find.text('Custom +10%'), findsOneWidget);

        // Tap Custom +10%
        await tester.tap(find.text('Custom +10%'));
        await tester.pumpAndSettle();

        // Should show warning banner
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is RichText &&
                widget.text.toPlainText().contains(
                  'Above the ~3–5%/week guideline',
                ),
          ),
          findsOneWidget,
        );

        // Tap Apply
        await tester.tap(find.text('SET NEW WEIGHT'));
        await tester.pumpAndSettle();

        final updatedSquat = viewModel.selectedWorkout!.exercises.firstWhere(
          (e) => e.id == squat.id,
        );
        expect(updatedSquat.sets.first.targetWeight, 110.0);
      },
    );

    testWidgets('ShortOnTimeView renders adaptations and handles Start short', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(home: ShortOnTimeView(viewModel: viewModel)),
      );

      expect(find.textContaining('SHORT VERSION'), findsWidgets);
      expect(find.textContaining('~30 MIN'), findsWidgets);
      expect(find.text('START SHORT'), findsOneWidget);
      expect(find.text('Full version'), findsOneWidget);

      await tester.tap(find.text('START SHORT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(viewModel.isShortOnTimeMode, isTrue);
      viewModel.finishWorkout();
    });

    testWidgets(
      'ProgressView renders deload countdown, weekly sets, balance indicator and coaching card',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ProgressView(viewModel: viewModel)),
          ),
        );

        expect(find.text('PROGRESS'), findsOneWidget);
        expect(find.text('DELOAD'), findsOneWidget);
        expect(find.text('SETS PER WEEK'), findsOneWidget);
        expect(find.text('TARGET 10–20'), findsOneWidget);
        expect(find.text('BALANCED'), findsOneWidget);
        expect(find.text('COACHING TIP'), findsOneWidget);
        expect(find.text('Add sets'), findsOneWidget);

        // Test Add sets tap
        await tester.tap(find.text('Add sets'));
        await tester.pumpAndSettle();
        expect(find.text('Sets added ✓'), findsOneWidget);
      },
    );
  });

  group('Turn 10: Advanced Guardrails Unit & Logic Tests', () {
    test('10b: Strength set started before 3:00 rest elapsed in Logger', () {
      // STR role with < 180s rest
      expect(
        DomainCalculations.isEarlyStrengthSet(
          role: ExerciseRole.str,
          restElapsedSeconds: 60,
        ),
        isTrue,
      );
      expect(
        DomainCalculations.isEarlyStrengthSet(
          role: ExerciseRole.str,
          restElapsedSeconds: 179,
        ),
        isTrue,
      );
      // STR role with >= 180s rest
      expect(
        DomainCalculations.isEarlyStrengthSet(
          role: ExerciseRole.str,
          restElapsedSeconds: 180,
        ),
        isFalse,
      );
      // Non-STR roles (HYP, ROT, WU) should not trigger early strength set tip
      expect(
        DomainCalculations.isEarlyStrengthSet(
          role: ExerciseRole.hyp,
          restElapsedSeconds: 45,
        ),
        isFalse,
      );
      expect(
        DomainCalculations.isEarlyStrengthSet(
          role: ExerciseRole.rot,
          restElapsedSeconds: 20,
        ),
        isFalse,
      );
    });

    test('10c: Rapid plan change alert / churn warning calculation', () {
      expect(DomainCalculations.isRapidPlanChange(changesCount: 0), isFalse);
      expect(DomainCalculations.isRapidPlanChange(changesCount: 2), isFalse);
      expect(DomainCalculations.isRapidPlanChange(changesCount: 3), isTrue);
      expect(DomainCalculations.isRapidPlanChange(changesCount: 5), isTrue);
    });

    test('10d: Skipped deload warning calculation', () {
      expect(
        DomainCalculations.isSkippedDeload(currentWeek: 5, deloadWeek: 6),
        isFalse,
      );
      expect(
        DomainCalculations.isSkippedDeload(currentWeek: 6, deloadWeek: 6),
        isFalse,
      );
      expect(
        DomainCalculations.isSkippedDeload(currentWeek: 7, deloadWeek: 6),
        isTrue,
      );
      expect(
        DomainCalculations.isSkippedDeload(currentWeek: 8, deloadWeek: 6),
        isTrue,
      );
    });

    test('10e: Light lift step warning (>5% calculation)', () {
      // 2.5 kg jump on 100 kg is 2.5% (<= 5%)
      expect(
        DomainCalculations.isPlateStepOverFivePercent(
          workingWeight: 100.0,
          unit: WeightUnit.kg,
        ),
        isFalse,
      );
      // 2.5 kg jump on 60 kg is ~4.16% (<= 5%)
      expect(
        DomainCalculations.isPlateStepOverFivePercent(
          workingWeight: 60.0,
          unit: WeightUnit.kg,
        ),
        isFalse,
      );
      // 2.5 kg jump on 40 kg is 6.25% (> 5%) -> Light lift step warning!
      expect(
        DomainCalculations.isPlateStepOverFivePercent(
          workingWeight: 40.0,
          unit: WeightUnit.kg,
        ),
        isTrue,
      );
      // 2.5 kg jump on 20 kg (empty bar or DB) is 12.5% (> 5%)
      expect(
        DomainCalculations.isPlateStepOverFivePercent(
          workingWeight: 20.0,
          unit: WeightUnit.kg,
        ),
        isTrue,
      );
      // For lbs: 5 lb jump on 80 lb is 6.25% (> 5%)
      expect(
        DomainCalculations.isPlateStepOverFivePercent(
          workingWeight: 80.0,
          unit: WeightUnit.lb,
        ),
        isTrue,
      );
      // 5 lb jump on 150 lb is 3.33% (<= 5%)
      expect(
        DomainCalculations.isPlateStepOverFivePercent(
          workingWeight: 150.0,
          unit: WeightUnit.lb,
        ),
        isFalse,
      );
    });

    test('10f: Coming back after 14+ days break detection', () {
      final now = DateTime(2026, 10, 2);
      final recentDate = DateTime(2026, 9, 28); // 4 days ago
      final layoffDate = DateTime(2026, 9, 15); // 17 days ago
      final exact14Days = DateTime(2026, 9, 18); // 14 days ago

      expect(
        DomainCalculations.isReturningAfterBreak(
          lastWorkoutDate: recentDate,
          now: now,
        ),
        isFalse,
      );
      expect(
        DomainCalculations.isReturningAfterBreak(
          lastWorkoutDate: layoffDate,
          now: now,
        ),
        isTrue,
      );
      expect(
        DomainCalculations.isReturningAfterBreak(
          lastWorkoutDate: exact14Days,
          now: now,
        ),
        isTrue,
      );
      expect(
        DomainCalculations.isReturningAfterBreak(
          lastWorkoutDate: null,
          now: now,
        ),
        isFalse,
      );
    });

    test('Guardrails dismissal and coachingTipsEnabled respect Settings', () {
      expect(viewModel.isTipDismissed('back_after_break'), isFalse);
      viewModel.dismissTip('back_after_break');
      expect(viewModel.isTipDismissed('back_after_break'), isTrue);
      expect(storageService.getDismissedTips(), contains('back_after_break'));

      // If coachingTips are disabled, guardrails should be muted
      viewModel.setCoachingTipsEnabled(false);
      expect(viewModel.coachingTipsEnabled, isFalse);
      expect(viewModel.hasSkippedDeload, isFalse);
      expect(viewModel.hasRapidPlanChanges, isFalse);
      expect(viewModel.isBackAfterBreak, isFalse);
    });
  });

  group('Turn 11: Notification Preferences & UI Tests', () {
    test(
      'Notification preferences toggles and quiet hours persistence',
      () async {
        final initialPrefs = viewModel.notificationPreferences;
        expect(initialPrefs.newAiPlan, isTrue);
        expect(initialPrefs.planEditedSummary, isTrue);
        expect(initialPrefs.timeToProgress, isTrue);
        expect(initialPrefs.restTimerCompletion, isTrue);
        expect(initialPrefs.quietHoursEnabled, isTrue);
        expect(initialPrefs.quietHoursStartHour, 22);
        expect(initialPrefs.quietHoursEndHour, 7);
        expect(initialPrefs.quietHoursRangeDisplay, '22:00 to 07:00');

        // Toggle newAiPlan off
        viewModel.toggleNotificationPref(newAiPlan: false);
        expect(viewModel.notificationPreferences.newAiPlan, isFalse);
        expect(storageService.getNotificationPreferences().newAiPlan, isFalse);

        // Set quiet hours schedule to 23:00 to 06:00
        viewModel.setQuietHoursSchedule(
          startHour: 23,
          startMinute: 0,
          endHour: 6,
          endMinute: 0,
        );
        expect(viewModel.notificationPreferences.quietHoursStartHour, 23);
        expect(viewModel.notificationPreferences.quietHoursEndHour, 6);
        expect(
          viewModel.notificationPreferences.quietHoursRangeDisplay,
          '23:00 to 06:00',
        );
        expect(
          storageService.getNotificationPreferences().quietHoursStartHour,
          23,
        );

        // Test permission simulation
        expect(viewModel.notificationPermissionGranted, isFalse);
        viewModel.requestNotificationPermission(granted: true);
        expect(viewModel.notificationPermissionGranted, isTrue);
      },
    );

    testWidgets(
      'NotificationsView renders switches, schedule and handles permission simulation',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(home: NotificationsView(viewModel: viewModel)),
        );

        expect(find.text('NOTIFICATIONS'), findsOneWidget);
        expect(find.text('New AI plan received'), findsOneWidget);
        expect(find.text('Plan edited summary'), findsOneWidget);
        expect(find.text('Time to progress alerts'), findsOneWidget);
        expect(find.text('Rest timer completion'), findsOneWidget);
        expect(find.text('Quiet hours enabled'), findsOneWidget);
        expect(find.text('Lock Screen Preview'), findsOneWidget);

        // Tap simulate permission button
        await tester.tap(find.byKey(const Key('simulate-permission-btn')));
        await tester.pumpAndSettle();

        expect(
          find.text('"Workout Planner" Would Like to Send You Notifications'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('notif-perm-allow-btn')), findsOneWidget);

        await tester.tap(find.byKey(const Key('notif-perm-allow-btn')));
        await tester.pumpAndSettle();

        expect(viewModel.notificationPermissionGranted, isTrue);
        expect(find.text('Allowed · Active'), findsOneWidget);

        // Toggle rest timer switch
        await tester.tap(find.byKey(const Key('switch-rest-timer')));
        await tester.pumpAndSettle();
        expect(viewModel.notificationPreferences.restTimerCompletion, isFalse);
      },
    );

    testWidgets(
      'LockScreenPreviewSheet renders Dynamic Island, Live Activity and GO Alert',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LockScreenPreviewSheet(viewModel: viewModel),
              ),
            ),
          ),
        );

        expect(find.text('LOCK SCREEN & LIVE ACTIVITY'), findsOneWidget);
        expect(find.text('Rest 02:45'), findsOneWidget);
        expect(
          find.byKey(const Key('lock-screen-live-activity-card')),
          findsOneWidget,
        );
        expect(find.text('Back Squat'), findsOneWidget);
        expect(find.text('Set 3: 100 kg × 4'), findsOneWidget);
        expect(
          find.byKey(const Key('rest-timer-go-alert-banner')),
          findsOneWidget,
        );
        expect(find.text('REST COMPLETE · READY TO GO'), findsOneWidget);
        expect(find.text('DONE'), findsOneWidget);
      },
    );
  });
}
