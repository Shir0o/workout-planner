// Smoke test against a real Worker. Skipped unless API_BASE_URL is set:
//   cd backend && npx wrangler d1 migrations apply workout-planner-db --local && npx wrangler dev
//   flutter test test/integration --dart-define=API_BASE_URL=http://127.0.0.1:8787
@Tags(['integration'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/config/api_config.dart';
import 'package:workout_planner/data/services/api_client.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/secret_store.dart';
import 'package:workout_planner/data/services/sync_service.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

int _rpcId = 0;

/// One JSON-RPC call to the stateless MCP endpoint.
Future<Map<String, dynamic>> _mcp(
  String url,
  String method, [
  Map<String, dynamic>? params,
]) async {
  final res = await http.post(
    Uri.parse(url),
    headers: {
      'Accept': 'application/json, text/event-stream',
      'Content-Type': 'application/json',
    },
    body: jsonEncode({
      'jsonrpc': '2.0',
      'id': ++_rpcId,
      'method': method,
      'params': ?params,
    }),
  );
  expect(res.statusCode, 200, reason: res.body);
  final body = jsonDecode(res.body) as Map<String, dynamic>;
  expect(body['error'], isNull, reason: res.body);
  return body['result'] as Map<String, dynamic>;
}

Future<Map<String, dynamic>> _tool(
  String url,
  String name,
  Map<String, dynamic> args,
) async {
  final result = await _mcp(url, 'tools/call', {
    'name': name,
    'arguments': args,
  });
  expect(result['isError'], isNot(true), reason: jsonEncode(result));
  final text = (result['content'] as List).first['text'] as String;
  return jsonDecode(text) as Map<String, dynamic>;
}

void main() {
  test('register → push → MCP edit → sync → undo → history → delete', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = LocalStorageService(await SharedPreferences.getInstance());
    final api = ApiClient(baseUrl: kApiBaseUrl);
    final secrets = MemorySecretStore();
    final vm = WorkoutViewModel(storageService: storage);
    final sync = SyncService(api: api, storage: storage, secrets: secrets);
    sync.attach(vm);

    await vm.connectAi(clientName: 'Claude', canWrite: true);
    final mcpUrl = vm.mcpServerUrl;
    final secret = (await secrets.read(SyncService.deviceSecretKey))!;
    expect(mcpUrl, contains('/mcp/wp_'));
    expect((await api.getPlan(secret)).version, 1);

    await _mcp(mcpUrl, 'initialize', {
      'protocolVersion': '2025-06-18',
      'capabilities': {},
      'clientInfo': {'name': 'smoke', 'version': '1.0.0'},
    });
    final edit = await _tool(mcpUrl, 'update_exercise', {
      'workoutKey': 'A',
      'exerciseId': 'a-sq',
      'changes': {'sets': 4, 'reps': 3},
      'rationale': 'Lower my squat to 4×3 this week',
    });
    expect(edit['version'], 2);

    await sync.sync();
    final change = vm.latestAiChange!;
    expect(change.clientName, 'Claude');
    final squat = vm.currentPlan!.workouts.first.exercises.first;
    expect(squat.sets.map((s) => s.targetReps).toSet(), {3});
    expect(squat.changedByAi, isTrue);

    expect(await vm.undoChange(change.id), isTrue);
    expect(
      vm.currentPlan!.workouts.first.exercises.first.sets.first.targetReps,
      4,
    );
    expect((await api.getPlan(secret)).version, 3);

    vm.startWorkout();
    vm.completeCurrentFocusSet();
    vm.finishWorkout();
    await sync.sync();
    final history = await _tool(mcpUrl, 'get_history', {});
    expect(jsonEncode(history), contains(vm.sessionLogs.single.id));

    await vm.deleteRemoteAccountOnly();
    expect(vm.hasAccount, isFalse);
    await expectLater(
      api.getPlan(secret),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );

    sync.stop();
    vm.dispose();
  }, skip: kApiBaseUrl.isEmpty ? 'needs --dart-define=API_BASE_URL' : false);
}
