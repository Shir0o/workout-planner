import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/api_client.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/secret_store.dart';
import 'package:workout_planner/data/services/sync_service.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/account_recovery_view.dart';
import 'package:workout_planner/ui/views/connect_ai_view.dart';
import 'package:workout_planner/ui/views/onboarding_view.dart';
import 'package:workout_planner/ui/views/paywall_sheet.dart';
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

  test('Notice at Collection summary names every account-creation trigger', () {
    final summary = kNoticeAtCollectionSummary.toLowerCase();
    expect(summary, contains('connect'));
    expect(summary, contains('trial'));
    expect(summary, contains('purchase'));
    expect(summary, contains('recovery code'));
    expect(summary, contains('anonymous account'));
  });

  group('Public disclosures name every account-creation trigger', () {
    for (final path in [
      'site/privacy.html',
      'site/terms.html',
      'site/index.html',
    ]) {
      test(path, () {
        final html = File(path).readAsStringSync().toLowerCase();
        expect(html, contains('connect an ai'));
        expect(html, contains('trial'));
        expect(html, contains('purchase'));
        expect(html, contains('recovery code'));
        expect(html, contains('anonymous account'));
        expect(html, isNot(contains('account is created only when')));
        expect(
          html,
          isNot(contains('tapping connect ai creates an anonymous account')),
        );
        expect(
          html,
          isNot(
            contains('account is created when you connect an ai. the current'),
          ),
        );
      });
    }
  });

  group('Privacy policy CCPA/CPRA disclosures', () {
    late String html;

    setUpAll(() {
      html = File('site/privacy.html').readAsStringSync().toLowerCase();
    });

    test(
      'enumerates categories, sources, purposes, third parties, and rights',
      () {
        expect(html, contains('california consumer privacy act'));
        expect(html, contains('california privacy rights act'));
        expect(html, contains('categories of personal information'));
        expect(html, contains('sources'));
        expect(html, contains('business or commercial purposes'));
        expect(html, contains('categories of third parties'));
        expect(html, contains('right to know'));
        expect(html, contains('right to delete'));
        expect(html, contains('authorized agent'));
      },
    );

    test('states no sale or sharing and non-discrimination', () {
      expect(html, contains('we do not sell or share personal information'));
      expect(html, contains('we have not sold or shared personal information'));
      expect(html, contains('will not deny you service'));
      expect(html, contains('global privacy control'));
    });

    test('discloses web localStorage storage for the device secret', () {
      expect(
        html,
        isNot(
          contains(
            'on web, all of this local data stays in local preferences storage. '
            'the device secret used for the optional server account is kept in '
            'the platform secure store',
          ),
        ),
      );
      expect(
        html,
        contains(
          "on web, the device secret is stored in this site's browser local "
          'storage',
        ),
      );
      expect(
        html,
        contains(
          "on web, the device secret is stored in the browser's local storage",
        ),
      );
      expect(
        html,
        isNot(
          contains(
            'ai tokens can be scoped and revoked. the app keeps the device '
            'secret in the platform secure store.</p>',
          ),
        ),
      );
    });
  });

  testWidgets(
    'Pro paywall shows Notice at Collection before starting a trial',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final vm = WorkoutViewModel();
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        MaterialApp(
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

      final notice = find.byKey(const Key('paywall-notice-at-collection'));
      expect(notice, findsOneWidget);
      expect(
        find.byKey(const Key('paywall-privacy-policy-link')),
        findsOneWidget,
      );
      expect(find.text('NOTICE AT COLLECTION'), findsOneWidget);

      final noticeTop = tester.getTopLeft(notice).dy;
      final ctaTop = tester
          .getTopLeft(find.byKey(const Key('paywall-start-trial-btn')))
          .dy;
      expect(noticeTop, lessThan(ctaTop));
    },
  );

  testWidgets(
    'Account recovery shows Notice at Collection before creating a code',
    (tester) async {
      final vm = WorkoutViewModel();
      addTearDown(vm.dispose);

      await tester.pumpWidget(
        MaterialApp(home: AccountRecoveryView(viewModel: vm)),
      );
      await tester.pumpAndSettle();

      final notice = find.byKey(const Key('recovery-notice-at-collection'));
      expect(notice, findsOneWidget);
      expect(
        find.byKey(const Key('recovery-privacy-policy-link')),
        findsOneWidget,
      );
      expect(find.text('NOTICE AT COLLECTION'), findsOneWidget);

      final noticeTop = tester.getTopLeft(notice).dy;
      final createTop = tester
          .getTopLeft(find.byKey(const Key('recovery-create-btn')))
          .dy;
      expect(noticeTop, lessThan(createTop));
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
