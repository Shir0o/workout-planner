import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/api_client.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/secret_store.dart';
import 'package:workout_planner/data/services/sync_service.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/connect_ai_view.dart';
import 'package:workout_planner/ui/views/privacy_view.dart';

import 'support/fake_worker.dart';

void main() {
  late FakeWorker worker;
  late WorkoutViewModel vm;
  late SyncService sync;
  String? clipboard;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final storage = LocalStorageService(await SharedPreferences.getInstance());
    worker = FakeWorker();
    vm = WorkoutViewModel(storageService: storage);
    sync = SyncService(
      api: ApiClient(baseUrl: FakeWorker.baseUrl, client: worker.client),
      storage: storage,
      secrets: MemorySecretStore(),
    );
    sync.attach(vm);
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
  });

  tearDown(() {
    sync.stop();
    vm.dispose();
  });

  Future<void> pumpView(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: ConnectAiView(viewModel: vm)));
    await tester.pumpAndSettle();
  }

  testWidgets('Connect registers, creates a token and shows the URL once', (
    tester,
  ) async {
    await pumpView(tester);
    expect(
      find.byKey(const Key('connect-ai-server-not-configured')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('connect-ai-connect-btn')));
    await tester.pumpAndSettle();
    expect(find.text('CONNECT AN AI'), findsOneWidget);

    await tester.tap(find.byKey(const Key('connect-ai-name-chatgpt')));
    await tester.tap(find.byKey(const Key('connect-ai-access-read')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('connect-ai-create-btn')));
    await tester.pumpAndSettle();

    expect(
      worker.calls,
      containsAllInOrder(['POST /v1/register', 'POST /v1/tokens']),
    );
    expect(worker.tokens.single['clientName'], 'ChatGPT');
    expect(worker.tokens.single['scopes'], ['read']);
    expect(worker.version, 1, reason: 'plan uploaded before the URL is shown');
    expect(vm.hasAccount, isTrue);

    final url = vm.mcpServerUrl;
    expect(url, startsWith('${FakeWorker.baseUrl}/mcp/wp_'));
    expect(find.text(url), findsOneWidget);
    expect(find.text('YOUR MCP URL · SHOWN ONCE'), findsOneWidget);
    expect(find.byKey(const Key('connect-ai-url-hint')), findsOneWidget);
    expect(find.text('ChatGPT'), findsOneWidget);
    expect(find.text('CONNECTED · 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('copy-server-url-btn')));
    await tester.pump();
    expect(clipboard, url);

    await tester.ensureVisible(
      find.byKey(const Key('connect-ai-url-done-btn')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('connect-ai-url-done-btn')));
    await tester.pumpAndSettle();
    expect(find.text(url), findsNothing);
    expect(find.byKey(const Key('connect-ai-masked-url')), findsOneWidget);
    expect(find.byKey(const Key('connect-ai-add-btn')), findsOneWidget);
  });

  testWidgets('Leaving the screen hides the URL', (tester) async {
    await vm.connectAi(clientName: 'Claude', canWrite: true);
    final url = vm.mcpServerUrl;
    await pumpView(tester);
    expect(find.text(url), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await pumpView(tester);
    expect(find.text(url), findsNothing);
    expect(find.text('Claude'), findsOneWidget);
  });

  testWidgets('Other lets the user type a name', (tester) async {
    await pumpView(tester);
    await tester.tap(find.byKey(const Key('connect-ai-connect-btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connect-ai-access-readwrite')), findsNothing);
    await tester.tap(find.byKey(const Key('connect-ai-name-other')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('connect-ai-name-other-field')),
      'Le Chat',
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('connect-ai-create-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('connect-ai-create-btn')));
    await tester.pumpAndSettle();

    expect(worker.tokens.single['clientName'], 'Le Chat');
    expect(worker.tokens.single['scopes'], ['read']);
  });

  testWidgets('Pro can create a read & write token', (tester) async {
    vm.activateProSubscription();
    await pumpView(tester);
    await tester.tap(find.byKey(const Key('connect-ai-connect-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('connect-ai-access-readwrite')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('connect-ai-create-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('connect-ai-create-btn')));
    await tester.pumpAndSettle();

    expect(worker.tokens.single['clientName'], 'Claude');
    expect(worker.tokens.single['scopes'], ['read', 'write']);
  });

  testWidgets('Toggle and revoke call the server', (tester) async {
    await vm.connectAi(clientName: 'Claude', canWrite: true);
    vm.clearNewMcpUrl();
    final id = vm.connectedAis.single.id;
    await pumpView(tester);
    worker.requests.clear();

    await tester.ensureVisible(find.byKey(Key('ai-$id-write-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('ai-$id-write-toggle')));
    await tester.pumpAndSettle();
    expect(worker.calls, ['PATCH /v1/tokens/$id']);
    expect(worker.tokens.single['scopes'], ['read']);
    expect(vm.connectedAis.single.canWrite, isFalse);

    await tester.ensureVisible(find.byKey(Key('ai-$id-revoke-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('ai-$id-revoke-btn')));
    await tester.pumpAndSettle();
    expect(worker.calls.last, 'DELETE /v1/tokens/$id');
    expect(worker.tokens.single['revoked'], isTrue);
    expect(find.text('CONNECTED · 0'), findsOneWidget);
  });

  testWidgets('A failed call shows an error and keeps the list', (
    tester,
  ) async {
    await vm.connectAi(clientName: 'Claude', canWrite: true);
    vm.clearNewMcpUrl();
    final id = vm.connectedAis.single.id;
    await pumpView(tester);

    worker.offline = true;
    await tester.ensureVisible(find.byKey(Key('ai-$id-revoke-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('ai-$id-revoke-btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't revoke"), findsOneWidget);
    expect(vm.connectedAis, hasLength(1));
  });

  testWidgets('Privacy revoke all calls DELETE /v1/tokens', (tester) async {
    await vm.connectAi(clientName: 'Claude', canWrite: true);
    await vm.connectAi(clientName: 'Gemini', canWrite: false);
    worker.requests.clear();

    await tester.pumpWidget(MaterialApp(home: PrivacyView(viewModel: vm)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('revoke-all-ai-access-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('revoke-all-confirm-btn')));
    await tester.pumpAndSettle();

    expect(worker.calls, ['DELETE /v1/tokens']);
    expect(worker.tokens.every((t) => t['revoked'] == true), isTrue);
    expect(vm.connectedAis, isEmpty);
    expect(find.text('All AI access revoked'), findsOneWidget);
  });
}
