import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/data_export_service.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/theme/app_theme.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/delete_account_view.dart';
import 'package:workout_planner/ui/views/delete_success_view.dart';
import 'package:workout_planner/ui/views/export_data_sheet.dart';
import 'package:workout_planner/ui/views/hold_to_confirm_delete_view.dart';
import 'package:workout_planner/ui/views/privacy_view.dart';
import 'package:workout_planner/ui/widgets/hold_to_delete_button.dart';

Future<void> _confirmHold(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('hold-to-delete-gesture'))),
  );
  for (int i = 0; i < 35; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

WorkoutSessionLog _sampleLog() {
  final start = DateTime(2026, 9, 3, 7, 12);
  return WorkoutSessionLog(
    id: 'session-1',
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Turn 12: DataExportService Unit Tests', () {
    test('generateJson outputs valid pretty-printed JSON with all metadata and plans', () {
      final activePlan = SeedData.createGalpinFullBodyPlan();
      final otherPlans = SeedData.createSeedOtherPlans();
      final sessionLogs = [_sampleLog()];

      final jsonStr = DataExportService.generateJson(
        activePlan: activePlan,
        otherPlans: otherPlans,
        sessionLogs: sessionLogs,
        preferredUnit: WeightUnit.kg,
        loggerView: 'focus',
        progressionReminderWeeks: 2,
        coachingTipsEnabled: true,
        userEmail: 'alex@hey.com',
      );

      expect(jsonStr, isNotEmpty);
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;

      expect(decoded['app'], 'Workout Planner');
      expect(decoded['version'], '1.0.0');
      expect(decoded['account']['userEmail'], 'alex@hey.com');
      expect(decoded['settings']['preferredUnit'], 'kg');
      expect(decoded['settings']['loggerView'], 'focus');
      expect(decoded['settings']['progressionReminderWeeks'], 2);
      expect(decoded['settings']['coachingTipsEnabled'], isTrue);

      final plans = decoded['plans'] as List<dynamic>;
      expect(plans.length, 3); // 1 active + 2 other plans
      expect(plans.first['name'], 'Full Body 3×');
      expect(plans.first['status'], 'active');

      final sessions = decoded['sessionLogs'] as List<dynamic>;
      expect(sessions.length, 1);
      expect(sessions.first['workoutKey'], 'A');
    });

    test('generateJson includes stored personal and account metadata', () {
      final plan = SeedData.createGalpinFullBodyPlan();
      final jsonStr = DataExportService.generateJson(
        activePlan: plan,
        otherPlans: const [],
        sessionLogs: [_sampleLog()],
        preferredUnit: WeightUnit.kg,
        loggerView: 'focus',
        progressionReminderWeeks: 2,
        coachingTipsEnabled: true,
        userEmail: 'alex@hey.com',
        hasAccount: true,
        userId: 'user-1',
        connectedAis: const [
          ConnectedAi(
            id: 'ai-1',
            name: 'Claude',
            lastUsed: '2026-12-18',
            canRead: true,
            canWrite: false,
          ),
        ],
        entitlement: Entitlement(
          tier: SubscriptionTier.pro,
          periodEndsAt: DateTime.utc(2027, 1, 1),
          canWrite: true,
        ),
        subscriptionInfo: const SubscriptionInfo(
          tier: SubscriptionTier.pro,
          billingCycle: BillingCycle.yearly,
        ),
        heldAiEdits: [
          HeldAiEdit(
            id: 'edit-1',
            aiName: 'Claude',
            summary: 'Increase squat load',
            details: 'Add 2.5 kg',
            timestamp: DateTime.utc(2026, 12, 18),
          ),
        ],
        planChanges: [
          PlanChange(
            id: 'change-1',
            source: PlanChangeSource.ai,
            clientName: 'Claude',
            summary: 'Adjusted week 2',
            before: plan,
            after: plan,
            createdAt: DateTime.utc(2026, 12, 18),
          ),
        ],
        pendingPlanChangeId: 'change-2',
        activeSession: ActiveSession(
          workoutId: 'workout-a',
          startedAt: DateTime.utc(2026, 12, 19, 7),
        ),
        notificationPreferences: const NotificationPreferences(
          newAiPlan: false,
          quietHoursStartHour: 21,
        ),
        dismissedTips: const ['early-rest'],
        syncOutbox: const [
          {'op': 'plan_update', 'planVersion': 3},
        ],
        sessionTombstones: const ['session-9'],
        coachClients: const [],
        clientCoachRelationship: const ClientCoachRelationship(),
      );

      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;

      expect(decoded['account']['hasAccount'], isTrue);
      expect(decoded['account']['userId'], 'user-1');
      expect(decoded['connectedAis'].single['name'], 'Claude');
      expect(decoded['connectedAis'].single['canWrite'], isFalse);
      expect(decoded['entitlement']['tier'], 'pro');
      expect(decoded['entitlement']['canWrite'], isTrue);
      expect(decoded['subscription']['billingCycle'], 'yearly');
      expect(decoded['heldAiEdits'].single['summary'], 'Increase squat load');
      expect(decoded['planChanges'].single['clientName'], 'Claude');
      expect(decoded['pendingPlanChangeId'], 'change-2');
      expect(decoded['activeSession']['workoutId'], 'workout-a');
      expect(decoded['notificationPreferences']['newAiPlan'], isFalse);
      expect(decoded['notificationPreferences']['quietHoursStartHour'], 21);
      expect(decoded['dismissedTips'], ['early-rest']);
      expect(decoded['syncOutbox'].single['op'], 'plan_update');
      expect(decoded['sessionTombstones'], ['session-9']);
      expect(decoded['coachClients'], isEmpty);
      expect(decoded['clientCoachRelationship']['hasCoach'], isFalse);
    });

    test('generateCsv outputs expected headers and rows per set', () {
      final csvStr = DataExportService.generateCsv(
        sessionLogs: [_sampleLog()],
        unit: WeightUnit.kg,
      );

      final lines = csvStr.trim().split('\n');
      expect(lines.first, 'date,workout,exercise,set,weight_kg,reps,e1rm');
      expect(lines.length, 3); // header + 2 sets

      // Check first data row format
      final firstDataRow = lines[1].split(',');
      expect(firstDataRow.length, 7);
      expect(firstDataRow[1], 'Workout A'); // workout
      expect(firstDataRow[2], 'Back squat'); // exercise
      expect(firstDataRow[3], '1'); // set number
      expect(double.parse(firstDataRow[4]), 100.0); // weight
      expect(int.parse(firstDataRow[5]), 4); // reps
      expect(double.parse(firstDataRow[6]), greaterThan(100.0)); // e1rm
    });

    test('generateCsv converts weights to the requested unit', () {
      final csvStr = DataExportService.generateCsv(
        sessionLogs: [_sampleLog()],
        unit: WeightUnit.lb,
      );

      final lines = csvStr.trim().split('\n');
      expect(lines.first, 'date,workout,exercise,set,weight_lb,reps,e1rm');
      final firstDataRow = lines[1].split(',');
      expect(double.parse(firstDataRow[4]), closeTo(220.5, 0.1));
      expect(double.parse(firstDataRow[6]), greaterThan(200.0));
    });
  });

  group('Turn 12: PrivacyView & AI Access Widget Tests', () {
    testWidgets(
      'PrivacyView renders AI access list, scopes, and handles revoke all',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);
        viewModel.setStateForTest(
          hasAccount: true,
          connectedAis: SeedData.createSeedConnectedAis(),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: PrivacyView(viewModel: viewModel),
          ),
        );
        await tester.pumpAndSettle();

        // Check title and description
        expect(find.text('PRIVACY'), findsOneWidget);
        expect(find.text('AI ACCESS'), findsOneWidget);
        expect(find.text('Claude'), findsOneWidget);
        expect(find.text('ChatGPT'), findsOneWidget);
        expect(find.text('Revoke all AI access'), findsOneWidget);
        // With an account connected, only Delete account is offered; there is
        // no local-only erase row.
        expect(find.text('Delete account'), findsOneWidget);
        expect(find.text('Erase local data'), findsNothing);

        // Tap Revoke all AI access
        await tester.tap(find.byKey(const Key('revoke-all-ai-access-btn')));
        await tester.pumpAndSettle();

        // Action sheet / dialog asks to confirm
        expect(find.text('REVOKE ALL AI ACCESS'), findsOneWidget);
        await tester.tap(find.byKey(const Key('revoke-all-confirm-btn')));
        await tester.pumpAndSettle();

        // Connected AIs should now be empty and section removed
        expect(viewModel.connectedAis, isEmpty);
        expect(find.text('Claude'), findsNothing);

        viewModel.dispose();
      },
    );

    testWidgets(
      'PrivacyView shows offline notice when no remote account connected',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);

        await viewModel.deleteRemoteAccountOnly();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: PrivacyView(viewModel: viewModel),
          ),
        );
        await tester.pumpAndSettle();

        // Notice should be present
        expect(find.textContaining('Offline-only mode'), findsOneWidget);
        // Delete account should NOT be visible, but local erase is
        expect(find.text('Delete account'), findsNothing);
        expect(find.text('Erase local data'), findsOneWidget);
        // Export all data remains visible
        expect(find.text('Export all data'), findsOneWidget);

        viewModel.dispose();
      },
    );

    testWidgets('local-only erase flow wipes local data without an account', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LocalStorageService(prefs);
      final viewModel = WorkoutViewModel(storageService: storage);
      viewModel.setStateForTest(sessionLogs: [_sampleLog()], hasAccount: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: PrivacyView(viewModel: viewModel),
        ),
      );
      await tester.pumpAndSettle();

      final eraseRow = find.byKey(const Key('privacy-erase-local-data-btn'));
      await tester.ensureVisible(eraseRow);
      await tester.tap(eraseRow);
      await tester.pumpAndSettle();

      expect(find.text('ERASE DATA'), findsOneWidget);
      expect(find.text('Keep my data on this phone'), findsNothing);

      await tester.tap(find.byKey(const Key('delete-continue-btn')));
      await tester.pumpAndSettle();

      expect(find.text("THIS CAN'T BE UNDONE"), findsOneWidget);
      expect(find.textContaining('Server copy'), findsNothing);
      expect(find.textContaining('Sign-in'), findsNothing);
      expect(
        find.textContaining('Erased from this phone right away.'),
        findsOneWidget,
      );

      await _confirmHold(tester);

      expect(viewModel.sessionLogs, isEmpty);
      expect(viewModel.hasAccount, isFalse);
      expect(find.text('ERASE DATA'), findsNothing);
      viewModel.dispose();
    });

    testWidgets(
      'HoldToConfirmDeleteView notes offline delete is queued when account connected',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);
        viewModel.setStateForTest(
          hasAccount: true,
          connectedAis: SeedData.createSeedConnectedAis(),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: HoldToConfirmDeleteView(
              viewModel: viewModel,
              eraseEverything: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('queued'), findsOneWidget);
        expect(
          find.textContaining('Erased from our server right away.'),
          findsNothing,
        );
        viewModel.dispose();
      },
    );
  });

  group('Turn 12: ExportDataSheet Widget Tests', () {
    testWidgets(
      'ExportDataSheet toggles format between JSON and CSV and copies export',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: ExportDataSheet(viewModel: viewModel)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('EXPORT YOUR DATA'), findsOneWidget);
        expect(find.text('Plans'), findsOneWidget);
        expect(find.text('Workout logs'), findsOneWidget);
        expect(find.text('JSON'), findsOneWidget);
        expect(find.text('CSV'), findsOneWidget);
        expect(find.textContaining('shared clipboard'), findsOneWidget);

        // Tap CSV format
        await tester.tap(find.byKey(const Key('export-format-csv')));
        await tester.pumpAndSettle();

        // Tap Export button
        await tester.tap(find.byKey(const Key('export-action-btn')));
        await tester.pumpAndSettle();

        expect(find.text('COPIED · CLEARS IN 60S'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        viewModel.dispose();
      },
    );

    testWidgets(
      'ExportDataSheet copies JSON containing connected AI metadata',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);
        viewModel.setStateForTest(
          hasAccount: true,
          connectedAis: SeedData.createSeedConnectedAis(),
        );

        String? clipboard;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboard = (call.arguments as Map)['text'] as String;
              }
              return null;
            });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: ExportDataSheet(viewModel: viewModel)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('export-action-btn')));
        await tester.pumpAndSettle();

        expect(clipboard, isNotNull);
        final decoded = jsonDecode(clipboard!) as Map<String, dynamic>;
        expect(decoded['connectedAis'], isNotEmpty);
        expect(decoded['connectedAis'][0]['name'], 'Claude');
        expect(decoded['account']['hasAccount'], isTrue);
        expect(decoded.containsKey('entitlement'), isTrue);
        expect(decoded.containsKey('planChanges'), isTrue);

        await tester.pumpWidget(const SizedBox());
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
        viewModel.dispose();
      },
    );

    testWidgets(
      'ExportDataSheet clears the clipboard after the delay if unchanged',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);

        String? clipboard;
        var setDataCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboard = (call.arguments as Map)['text'] as String;
                setDataCalls++;
              } else if (call.method == 'Clipboard.getData') {
                return {'text': clipboard};
              }
              return null;
            });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: ExportDataSheet(viewModel: viewModel)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('export-action-btn')));
        await tester.pump();

        expect(clipboard, isNotNull);
        expect(clipboard, isNotEmpty);
        expect(setDataCalls, 1);

        await tester.pump(ExportDataSheet.clipboardAutoClearDelay);
        await tester.pumpAndSettle();

        expect(setDataCalls, 2);
        expect(clipboard, isEmpty);
        expect(find.textContaining('COPIED'), findsNothing);

        await tester.pumpWidget(const SizedBox());
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
        viewModel.dispose();
      },
    );

    testWidgets(
      'ExportDataSheet leaves the clipboard alone if the user replaced it',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);

        String? clipboard;
        var setDataCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboard = (call.arguments as Map)['text'] as String;
                setDataCalls++;
              } else if (call.method == 'Clipboard.getData') {
                return {'text': clipboard};
              }
              return null;
            });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: ExportDataSheet(viewModel: viewModel)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('export-action-btn')));
        await tester.pump();
        expect(clipboard, isNotNull);
        expect(clipboard, isNotEmpty);

        // The user pastes the export, then copies something else.
        clipboard = 'something else';
        await tester.pump(ExportDataSheet.clipboardAutoClearDelay);
        await tester.pumpAndSettle();

        expect(setDataCalls, 1);
        expect(clipboard, 'something else');

        await tester.pumpWidget(const SizedBox());
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
        viewModel.dispose();
      },
    );

    testWidgets('ExportDataSheet opens the import backup sheet', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LocalStorageService(prefs);
      final viewModel = WorkoutViewModel(storageService: storage);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(body: ExportDataSheet(viewModel: viewModel)),
        ),
      );
      await tester.pumpAndSettle();

      final importButton = find.byKey(const Key('import-backup-action'));
      await tester.ensureVisible(importButton);
      await tester.tap(importButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('import-backup-field')), findsOneWidget);

      viewModel.dispose();
    });
  });

  group('Turn 12: Delete Account & 3-Second Hold-to-Confirm Tests', () {
    testWidgets(
      'DeleteAccountView toggles choice and shows Apple Pro billing note',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);
        viewModel.setStateForTest(hasAccount: true);
        viewModel.startFreeTrial();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: DeleteAccountView(
              viewModel: viewModel,
              businessFeatures: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('DELETE ACCOUNT'), findsOneWidget);
        expect(find.text('Keep my data on this phone'), findsOneWidget);
        expect(find.text('Erase everything'), findsOneWidget);
        expect(find.text('Pro is billed by Apple'), findsOneWidget);

        // Select Erase everything
        await tester.tap(find.byKey(const Key('delete-choice-erase-all')));
        await tester.pumpAndSettle();

        // Tap continue
        await tester.tap(find.byKey(const Key('delete-continue-btn')));
        await tester.pumpAndSettle();

        expect(find.text('THIS CAN\'T BE UNDONE'), findsOneWidget);
        expect(find.text('HOLD TO DELETE'), findsWidgets);

        viewModel.dispose();
      },
    );

    testWidgets('HoldToDeleteButton completes callback on 3 second hold', (
      tester,
    ) async {
      bool confirmed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HoldToDeleteButton(
                duration: const Duration(seconds: 3),
                onConfirmed: () => confirmed = true,
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('hold-to-delete-gesture'))),
      );

      // 1.5 seconds in -> not confirmed
      for (int i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(confirmed, isFalse);

      // 2.0 more seconds -> reaches 3.5s -> confirmed
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(confirmed, isTrue);

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('HoldToDeleteButton cancels progress if user releases early', (
      tester,
    ) async {
      bool confirmed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HoldToDeleteButton(
                duration: const Duration(seconds: 3),
                onConfirmed: () => confirmed = true,
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('hold-to-delete-gesture'))),
      );

      // Hold for 1 second only
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(confirmed, isFalse);
    });

    testWidgets('DeleteSuccessView renders feedback and Back to Today button', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = LocalStorageService(prefs);
      final viewModel = WorkoutViewModel(storageService: storage);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: DeleteSuccessView(viewModel: viewModel),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ACCOUNT DELETED'), findsOneWidget);
      expect(find.textContaining('still on this phone'), findsOneWidget);
      expect(find.text('BACK TO TODAY'), findsOneWidget);
      expect(find.byKey(const Key('delete-success-queued-note')), findsNothing);

      viewModel.dispose();
    });

    testWidgets(
      'DeleteSuccessView notes when server delete is queued offline',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = LocalStorageService(prefs);
        final viewModel = WorkoutViewModel(storageService: storage);
        viewModel.setStateForTest(serverDeleteQueued: true);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: DeleteSuccessView(viewModel: viewModel),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('delete-success-queued-note')),
          findsOneWidget,
        );
        expect(find.textContaining('queued'), findsOneWidget);

        viewModel.dispose();
      },
    );
  });
}
