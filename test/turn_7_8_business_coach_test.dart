import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/api_client.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/secret_store.dart';
import 'package:workout_planner/data/services/sync_service.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/theme/app_theme.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/assign_plan_multi_client_sheet.dart';
import 'package:workout_planner/ui/views/client_detail_view.dart';
import 'package:workout_planner/ui/views/client_your_coach_view.dart';
import 'package:workout_planner/ui/views/clients_view.dart';
import 'package:workout_planner/ui/views/connect_ai_view.dart';
import 'package:workout_planner/ui/views/invite_client_sheet.dart';
import 'package:workout_planner/ui/views/paywall_sheet.dart';
import 'package:workout_planner/ui/views/plans_view.dart';
import 'package:workout_planner/ui/views/remove_client_sheet.dart';
import 'package:workout_planner/ui/views/subscription_view.dart';
import 'package:workout_planner/ui/views/today_view.dart';
import 'package:workout_planner/ui/views/trial_ending_flow_sheet.dart';

import 'support/fake_worker.dart';

void main() {
  group('Turn 7: Business Tiers & Paywall Sheet Tests', () {
    test('SubscriptionTier transitions and permissions logic', () {
      expect(SubscriptionTier.free.hasProAccess, isFalse);
      expect(SubscriptionTier.trial.hasProAccess, isTrue);
      expect(SubscriptionTier.pro.hasProAccess, isTrue);
      expect(SubscriptionTier.coach.hasProAccess, isTrue);

      final freeSub = const SubscriptionInfo(tier: SubscriptionTier.free);
      expect(freeSub.tier, SubscriptionTier.free);

      final trialSub = SubscriptionInfo(
        tier: SubscriptionTier.trial,
        trialStartDate: DateTime.now().subtract(const Duration(days: 5)),
        trialDaysTotal: 7,
      );
      expect(trialSub.trialDaysRemaining, lessThanOrEqualTo(2));
    });

    test('WorkoutViewModel subscription methods activate and switch tiers', () {
      final vm = WorkoutViewModel();
      expect(vm.subscriptionTier, SubscriptionTier.free);

      // Cancel to free
      vm.cancelSubscriptionToFree();
      expect(vm.subscriptionTier, SubscriptionTier.free);

      // Start trial
      vm.startFreeTrial(cycle: BillingCycle.monthly);
      expect(vm.subscriptionTier, SubscriptionTier.trial);
      expect(vm.subscriptionInfo.billingCycle, BillingCycle.monthly);

      // Switch cycle
      vm.switchBillingCycle(BillingCycle.yearly);
      expect(vm.subscriptionInfo.billingCycle, BillingCycle.yearly);

      // Activate Pro
      vm.activateProSubscription(cycle: BillingCycle.yearly);
      expect(vm.subscriptionTier, SubscriptionTier.pro);
      expect(vm.subscriptionInfo.yearlyPrice, 29.99);

      // Activate Coach (roster and held edit are provided explicitly)
      vm.setStateForTest(
        coachClients: SeedData.createSeedCoachClients(),
        heldAiEdit: SeedData.createSeedHeldAiEdit(),
      );
      vm.activateCoachSubscription();
      expect(vm.subscriptionTier, SubscriptionTier.coach);
      expect(vm.coachClients.length, greaterThanOrEqualTo(5));
      expect(vm.activeClientSeatCount, greaterThan(0));

      // Dismiss cards
      vm.dismissTrialEndingTodayCard();
      expect(vm.dismissedTrialEndingTodayCard, isTrue);

      vm.applyHeldAiEditWithPro();
      expect(vm.heldAiEdit, isNull);
    });

    testWidgets(
      'PaywallSheet displays comparison, prices, and activates trial',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = WorkoutViewModel();
        vm.cancelSubscriptionToFree();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open-paywall'),
                  onPressed: () => PaywallSheet.show(context, viewModel: vm),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open-paywall')));
        await tester.pumpAndSettle();

        expect(find.text('CONNECT YOUR AI'), findsOneWidget);
        expect(find.text('READ IS FREE · WRITE IS PRO'), findsOneWidget);
        expect(find.text('START 7-DAY FREE TRIAL'), findsOneWidget);

        // Switch to table tab
        await tester.tap(find.byKey(const Key('paywall-tab-table')));
        await tester.pumpAndSettle();
        expect(find.text('LET YOUR AI\nBUILD THE PLAN'), findsOneWidget);

        // Switch to monthly plan
        await tester.tap(find.byKey(const Key('paywall-select-monthly')));
        await tester.pumpAndSettle();

        // Start trial button
        await tester.tap(find.byKey(const Key('paywall-start-trial-btn')));
        await tester.pumpAndSettle();
        expect(vm.subscriptionTier, SubscriptionTier.trial);
      },
    );

    testWidgets('SubscriptionView displays Active Trial, Pro, and Free cards', (
      tester,
    ) async {
      final vm = WorkoutViewModel();
      vm.startFreeTrial();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SubscriptionView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SUBSCRIPTION'), findsOneWidget);
      expect(find.text('PRO TRIAL'), findsOneWidget);
      expect(find.byKey(const Key('subscription-trial-card')), findsOneWidget);

      // Change to coach
      vm.activateCoachSubscription();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('subscription-coach-card')), findsOneWidget);
      expect(find.text('COACH'), findsOneWidget);

      // Change to free
      vm.cancelSubscriptionToFree();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('subscription-free-card')), findsOneWidget);
      expect(find.text('FREE'), findsOneWidget);
    });

    testWidgets(
      'TrialEndingFlowSheet renders before/now comparison and continue free',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = WorkoutViewModel();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open-flow'),
                  onPressed: () =>
                      TrialEndingFlowSheet.show(context, viewModel: vm),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open-flow')));
        await tester.pumpAndSettle();

        expect(find.text('YOUR TRIAL\nHAS ENDED'), findsOneWidget);
        expect(find.text('Before'), findsOneWidget);
        expect(find.text('Now'), findsOneWidget);
        expect(find.text('Continue on Free'), findsOneWidget);
      },
    );

    testWidgets('a Free user with one archived plan sees the paywall', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final vm = WorkoutViewModel();
      vm.setStateForTest(otherPlans: [SeedData.createGalpinFullBodyPlan()]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: PlansView(viewModel: vm, businessFeatures: true),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('plans-new-plan-btn')));
      await tester.pumpAndSettle();

      expect(find.text('CONNECT YOUR AI'), findsOneWidget);
      expect(find.byKey(const Key('paywall-start-trial-btn')), findsOneWidget);
    });

    testWidgets('ConnectAiView tells a Free user that edits are held', (
      tester,
    ) async {
      final vm = WorkoutViewModel();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: ConnectAiView(viewModel: vm, businessFeatures: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-ai-free-banner')), findsOneWidget);

      vm.activateCoachSubscription();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-ai-free-banner')), findsNothing);
    });

    testWidgets(
      'TodayView renders Turn 7g trial ending card and Turn 7i held AI card',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final vm = WorkoutViewModel();
        vm.setStateForTest(heldAiEdit: SeedData.createSeedHeldAiEdit());
        vm.cancelSubscriptionToFree();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: TodayView(viewModel: vm, businessFeatures: true),
          ),
        );
        await tester.pumpAndSettle();

        // Turn 7i: Inactive dashed card for Free tier
        expect(find.byKey(const Key('today-held-ai-card')), findsOneWidget);
        expect(find.text('CLAUDE · NOT APPLIED'), findsOneWidget);

        // Set trial ending state with 5 days elapsed (2 days left)
        vm.startFreeTrial(
          trialStartDate: DateTime.now().subtract(const Duration(days: 5)),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('today-trial-ending-card')),
          findsOneWidget,
        );

        // Dismiss trial ending card
        await tester.tap(find.byKey(const Key('dismiss-trial-ending-btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('today-trial-ending-card')), findsNothing);
      },
    );
  });

  group('Turn 8: Coach Client Management Tests', () {
    testWidgets(
      'ClientsView renders seat count, tabs, client list and filters',
      (tester) async {
        final vm = WorkoutViewModel();
        vm.setStateForTest(coachClients: SeedData.createSeedCoachClients());
        vm.activateCoachSubscription();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: ClientsView(viewModel: vm),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('CLIENTS'), findsOneWidget);
        expect(find.textContaining('seats'), findsWidgets);
        expect(find.text('Maya Ruiz'), findsOneWidget);
        expect(find.text('Jonas Ott'), findsOneWidget);

        // Filter by 'To review'
        await tester.tap(find.byKey(const Key('client-tab-To review')));
        await tester.pumpAndSettle();
        expect(find.text('Maya Ruiz'), findsOneWidget);

        // Filter by 'Flags'
        await tester.tap(find.byKey(const Key('client-tab-Flags')));
        await tester.pumpAndSettle();
        expect(find.text('Jonas Ott'), findsOneWidget);
      },
    );

    testWidgets(
      'ClientDetailView and ClientReviewChangesView Keep/Revert flows',
      (tester) async {
        final vm = WorkoutViewModel();
        vm.setStateForTest(coachClients: SeedData.createSeedCoachClients());
        vm.activateCoachSubscription();
        final maya = vm.coachClients.firstWhere((c) => c.name == 'Maya Ruiz');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: ClientDetailView(viewModel: vm, client: maya),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('MAYA RUIZ'), findsOneWidget);
        expect(
          find.byKey(const Key('client-review-banner-btn')),
          findsOneWidget,
        );

        // Tap review banner to open review changes view
        await tester.tap(find.byKey(const Key('client-review-banner-btn')));
        await tester.pumpAndSettle();

        expect(find.text('REVIEW CHANGES'), findsOneWidget);
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.text('Bulgarian split squat'), findsAtLeastNWidgets(1));
        expect(find.text('KEEP ALL'), findsOneWidget);

        // Keep first change
        await tester.tap(find.byKey(const Key('keep-change-btn-c1')));
        await tester.pumpAndSettle();

        final updatedMaya = vm.coachClients.firstWhere((c) => c.id == maya.id);
        expect(
          updatedMaya.changesToReview
              .firstWhere((c) => c.id == 'c1')
              .reviewStatus,
          ChangeReviewStatus.kept,
        );
      },
    );

    testWidgets(
      'InviteClientSheet shows no static link and waits for server invites',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vm = WorkoutViewModel();
        vm.setStateForTest(coachClients: SeedData.createSeedCoachClients());
        vm.activateCoachSubscription();
        final initialCount = vm.coachClients.length;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open-invite'),
                  onPressed: () =>
                      InviteClientSheet.show(context, viewModel: vm),
                  child: const Text('Invite'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open-invite')));
        await tester.pumpAndSettle();

        expect(find.text('INVITE\nA CLIENT'), findsOneWidget);
        expect(find.text('SHARE INVITE'), findsOneWidget);
        expect(find.textContaining('alex-7Q4K'), findsNothing);
        expect(find.textContaining('wkp.app/j/'), findsNothing);
        expect(find.byKey(const Key('invite-client-copy-btn')), findsNothing);
        expect(
          find.byKey(const Key('invite-client-link-unavailable')),
          findsOneWidget,
        );

        final shareButton = tester.widget<ElevatedButton>(
          find.byKey(const Key('invite-client-share-btn')),
        );
        expect(shareButton.onPressed, isNull);
        expect(vm.coachClients.length, initialCount);
      },
    );

    testWidgets('AssignPlanMultiClientSheet multi-assigns plan to clients', (
      tester,
    ) async {
      final vm = WorkoutViewModel();
      vm.setStateForTest(coachClients: SeedData.createSeedCoachClients());
      vm.activateCoachSubscription();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const Key('open-assign'),
                onPressed: () =>
                    AssignPlanMultiClientSheet.show(context, viewModel: vm),
                child: const Text('Assign'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open-assign')));
      await tester.pumpAndSettle();

      expect(find.text('ASSIGN PLAN'), findsOneWidget);
      expect(find.text('After current block'), findsOneWidget);

      // Cycle plan
      await tester.tap(find.byKey(const Key('assign-plan-cycle-btn')));
      await tester.pumpAndSettle();

      // Submit assignment
      await tester.tap(find.byKey(const Key('assign-plan-submit-btn')));
      await tester.pumpAndSettle();
    });

    testWidgets('RemoveClientSheet opens and removes client', (tester) async {
      final vm = WorkoutViewModel();
      vm.setStateForTest(coachClients: SeedData.createSeedCoachClients());
      vm.activateCoachSubscription();
      final clientToRemove = vm.coachClients.last;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const Key('open-remove'),
                onPressed: () => RemoveClientSheet.show(
                  context,
                  viewModel: vm,
                  client: clientToRemove,
                ),
                child: const Text('Remove'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open-remove')));
      await tester.pumpAndSettle();

      expect(find.text('REMOVE DEV?'), findsOneWidget);
      expect(find.text('REMOVE CLIENT'), findsOneWidget);

      await tester.tap(find.byKey(const Key('remove-client-confirm-btn')));
      await tester.pumpAndSettle();

      expect(vm.coachClients.any((c) => c.id == clientToRemove.id), isFalse);
    });

    testWidgets('ClientYourCoachView allows leaving coach and retains trial', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final vm = WorkoutViewModel();
      vm.joinCoach(coachName: 'Coach Marcus', coachInitials: 'CM');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: ClientYourCoachView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('YOUR COACH'), findsOneWidget);
      expect(find.text('Coach Marcus'), findsOneWidget);
      expect(find.text('Leave coach'), findsOneWidget);

      await tester.tap(find.byKey(const Key('leave-coach-btn')));
      await tester.pumpAndSettle();

      expect(find.text('LEAVE COACH?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('confirm-leave-coach-btn')));
      await tester.pumpAndSettle();

      expect(vm.clientCoachRelationship.hasCoach, isFalse);
      expect(vm.subscriptionTier, SubscriptionTier.trial);
    });

    testWidgets(
      'ConnectAiView coach MCP hides URL until a server is configured',
      (tester) async {
        final vm = WorkoutViewModel();
        vm.setStateForTest(
          hasAccount: true,
          coachClients: SeedData.createSeedCoachClients(),
        );
        vm.activateCoachSubscription();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: ConnectAiView(viewModel: vm, businessFeatures: true),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('COACH MCP'), findsOneWidget);
        expect(find.textContaining('mcp.wkp.app'), findsNothing);
        expect(
          find.byKey(const Key('connect-ai-server-not-configured')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'ConnectAiView coach MCP derives its endpoint from the configured server',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final storage = LocalStorageService(
          await SharedPreferences.getInstance(),
        );
        final worker = FakeWorker();
        final vm = WorkoutViewModel(storageService: storage);
        final sync = SyncService(
          api: ApiClient(baseUrl: FakeWorker.baseUrl, client: worker.client),
          storage: storage,
          secrets: MemorySecretStore(),
        );
        sync.attach(vm);
        vm.setStateForTest(
          hasAccount: true,
          coachClients: SeedData.createSeedCoachClients(),
        );
        vm.activateCoachSubscription();

        String? clipboard;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboard = (call.arguments as Map)['text'] as String;
              }
              return null;
            });
        addTearDown(() async {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
          sync.stop();
          await tester.pumpWidget(const SizedBox());
          vm.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: ConnectAiView(viewModel: vm, businessFeatures: true),
          ),
        );
        await tester.pumpAndSettle();

        final expected = '${FakeWorker.baseUrl}/mcp';
        expect(find.text('COACH MCP'), findsOneWidget);
        expect(find.text(expected), findsOneWidget);
        expect(find.textContaining('mcp.wkp.app'), findsNothing);

        await tester.tap(find.byKey(const Key('copy-server-url-btn')));
        await tester.pump();
        expect(clipboard, expected);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 61));
      },
    );
  });
}
