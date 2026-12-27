import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/api_client.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/secret_store.dart';
import 'package:workout_planner/data/services/sync_service.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/connect_ai_view.dart';
import 'package:workout_planner/ui/views/onboarding_view.dart';
import 'package:workout_planner/ui/widgets/privacy_notice.dart';

import 'support/fake_worker.dart';

void main() {
  testWidgets(
    'Onboarding shows Notice at Collection and opens privacy policy',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = LocalStorageService(
        await SharedPreferences.getInstance(),
      );
      final vm = WorkoutViewModel(storageService: storage);
      addTearDown(vm.dispose);

      await tester.pumpWidget(MaterialApp(home: OnboardingView(viewModel: vm)));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('onboarding-notice-at-collection')),
        findsOneWidget,
      );
      expect(find.text('NOTICE AT COLLECTION'), findsOneWidget);

      final link = find.byKey(const Key('onboarding-privacy-policy-link'));
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();

      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.byKey(const Key('privacy-policy-url')), findsOneWidget);
      expect(
        find.textContaining(
          'The full privacy policy link is unavailable in this build. '
          'Please contact support before syncing or connecting an AI client.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('PRIVACY_POLICY_URL'), findsNothing);
    },
  );

  testWidgets(
    'Connect AI shows Notice at Collection before connect and inside connector sheet',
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
      addTearDown(sync.stop);
      addTearDown(vm.dispose);

      await tester.pumpWidget(MaterialApp(home: ConnectAiView(viewModel: vm)));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('connect-ai-notice-at-collection')),
        findsOneWidget,
      );
      expect(find.text('NOTICE AT COLLECTION'), findsOneWidget);

      final link = find.byKey(const Key('connect-ai-privacy-policy-link'));
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();

      expect(find.text('Privacy policy'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      final connectButton = find.byKey(const Key('connect-ai-connect-btn'));
      await tester.ensureVisible(connectButton);
      await tester.pumpAndSettle();
      await tester.tap(connectButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('connect-ai-sheet-notice-at-collection')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('connect-ai-sheet-privacy-policy-link')),
        findsOneWidget,
      );
      final noticeTop = tester
          .getTopLeft(
            find.byKey(const Key('connect-ai-sheet-notice-at-collection')),
          )
          .dy;
      final createTop = tester
          .getTopLeft(find.byKey(const Key('connect-ai-create-btn')))
          .dy;
      expect(noticeTop, lessThan(createTop));

      final sheetLink = find.byKey(
        const Key('connect-ai-sheet-privacy-policy-link'),
      );
      await tester.ensureVisible(sheetLink);
      await tester.pumpAndSettle();
      await tester.tap(sheetLink);
      await tester.pumpAndSettle();
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.byKey(const Key('privacy-policy-url')), findsOneWidget);
    },
  );

  group('openPrivacyPolicy', () {
    Future<void> pumpButton(
      WidgetTester tester,
      Future<void> Function(BuildContext context) onTap,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const Key('open-policy'),
                onPressed: () => onTap(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('launches a configured HTTPS URL externally', (tester) async {
      Uri? launched;
      await pumpButton(
        tester,
        (context) => openPrivacyPolicy(
          context,
          url: 'https://forma.example/privacy',
          launcher: (uri) async {
            launched = uri;
            return true;
          },
        ),
      );

      await tester.tap(find.byKey(const Key('open-policy')));
      await tester.pumpAndSettle();

      expect(launched, Uri.parse('https://forma.example/privacy'));
      expect(find.byKey(const Key('privacy-policy-url')), findsNothing);
    });

    testWidgets('rejects non-HTTPS URLs and falls back to the dialog', (
      tester,
    ) async {
      var launchCalls = 0;
      await pumpButton(
        tester,
        (context) => openPrivacyPolicy(
          context,
          url: 'http://forma.example/privacy',
          launcher: (uri) async {
            launchCalls += 1;
            return true;
          },
        ),
      );

      await tester.tap(find.byKey(const Key('open-policy')));
      await tester.pumpAndSettle();

      expect(launchCalls, 0);
      expect(find.byKey(const Key('privacy-policy-url')), findsOneWidget);
    });

    testWidgets('falls back to the dialog when launching fails', (
      tester,
    ) async {
      await pumpButton(
        tester,
        (context) => openPrivacyPolicy(
          context,
          url: 'https://forma.example/privacy',
          launcher: (uri) async => false,
        ),
      );

      await tester.tap(find.byKey(const Key('open-policy')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('privacy-policy-url')), findsOneWidget);
      expect(find.text('https://forma.example/privacy'), findsOneWidget);
    });
  });
}
