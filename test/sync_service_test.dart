import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sqlite_test_storage.dart';

import 'package:workout_planner/data/services/api_client.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/secret_store.dart';
import 'package:workout_planner/data/services/sync_service.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

import 'support/fake_worker.dart';

void _tickFirstSet(WorkoutViewModel target) {
  final exercise = target.selectedWorkout!.exercises.first;
  target.toggleSetCompleted(
    exerciseId: exercise.id,
    setId: exercise.sets.first.id,
  );
}

/// Renames Workout A's first exercise in a plan JSON map.
Map<String, dynamic> Function(Map<String, dynamic>) _renameFirst(String name) {
  return (plan) {
    final exercise =
        ((plan['workouts'] as List).first as Map)['exercises'] as List;
    (exercise.first as Map)['name'] = name;
    return plan;
  };
}

/// Renames exercise [index] of Workout A and marks it changed by AI, as the
/// Worker's MCP tools do.
Map<String, dynamic> Function(Map<String, dynamic>) _aiRename(
  int index,
  String name,
) {
  return (plan) {
    final exercises =
        ((plan['workouts'] as List).first as Map)['exercises'] as List;
    (exercises[index] as Map)
      ..['name'] = name
      ..['changedByAi'] = true
      ..['aiChangeDescription'] = 'Renamed to $name';
    return plan;
  };
}

/// Secure storage whose reads can fail; records every write in order.
class _FlakySecretStore extends MemorySecretStore {
  bool failReads = false;
  final List<String> writes = [];

  @override
  Future<String?> read(String key) async {
    if (failReads) throw Exception('keychain locked');
    return super.read(key);
  }

  @override
  Future<void> write(String key, String? value) {
    writes.add('$key=${value ?? 'null'}');
    return super.write(key, value);
  }
}

String _firstExercise(WorkoutViewModel vm) =>
    vm.currentPlan!.workouts.first.exercises.first.name;

String _firstExerciseOnServer(FakeWorker w) =>
    (((w.plan!['workouts'] as List).first as Map)['exercises'] as List)
            .first['name']
        as String;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeWorker worker;
  late LocalStorageService storage;
  late _FlakySecretStore secrets;
  late WorkoutViewModel vm;
  late SyncService sync;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await openSqliteTestStorage();
    worker = FakeWorker();
    secrets = _FlakySecretStore();
    vm = WorkoutViewModel(storageService: storage);
    sync = SyncService(
      api: ApiClient(baseUrl: FakeWorker.baseUrl, client: worker.client),
      storage: storage,
      secrets: secrets,
      pushDebounce: const Duration(hours: 1), // tests call sync() directly
    );
    sync.attach(vm);
  });

  tearDown(() {
    sync.stop();
    vm.dispose();
  });

  Future<void> connect() async {
    await vm.connectAi(clientName: 'Claude', canWrite: true);
    worker.requests.clear();
  }

  group('registration', () {
    test('does nothing until registered', () async {
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'Edited');
      await sync.sync();
      expect(worker.requests, isEmpty);
      expect(storage.getOutbox(), isEmpty);
      expect(sync.isRegistered, isFalse);
    });

    test(
      'connectAi registers, uploads plan and logs, returns the URL',
      () async {
        vm.startWorkout();
        vm.toggleSetCompleted(
          exerciseId: vm.selectedWorkout!.exercises.first.id,
          setId: vm.selectedWorkout!.exercises.first.sets.first.id,
        );
        vm.finishWorkout();

        await vm.connectAi(clientName: 'ChatGPT', canWrite: false);

        expect(sync.isRegistered, isTrue);
        expect(vm.hasAccount, isTrue);
        expect(storage.hasAccount(), isTrue);
        expect(storage.getUserId(), worker.userId);
        expect(
          await secrets.read(SyncService.deviceSecretKey),
          worker.deviceSecret,
        );
        expect(worker.version, 1);
        expect(_firstExerciseOnServer(worker), 'Back squat');
        expect(worker.sessions, hasLength(1));
        expect(storage.getPlanVersion(), 1);
        expect(storage.getOutbox(), isEmpty);
        expect(vm.mcpServerUrl, startsWith('${FakeWorker.baseUrl}/mcp/wp_'));
        expect(vm.connectedAis.single.name, 'ChatGPT');
        expect(vm.connectedAis.single.canWrite, isFalse);
        expect(worker.tokens.single['scopes'], ['read']);
      },
    );

    test('server set completion fields are not pushed', () async {
      final ex = vm.selectedWorkout!.exercises.first;
      vm.toggleSetCompleted(exerciseId: ex.id, setId: ex.sets.first.id);
      await connect();
      final set =
          ((((worker.plan!['workouts'] as List).first as Map)['exercises']
                          as List)
                      .first['sets']
                  as List)
              .first;
      expect(set['isCompleted'], isFalse);
      expect(set['actualWeight'], isNull);
    });
  });

  group('outbox', () {
    test('coalesces plan pushes and retries after a failure', () async {
      await connect();
      final workoutId = vm.currentPlan!.workouts.first.id;

      worker.offline = true;
      vm.renameWorkout(workoutId, 'First');
      vm.renameWorkout(workoutId, 'Second');
      expect(
        storage.getOutbox().where((o) => o['type'] == SyncService.opPutPlan),
        hasLength(1),
      );

      await sync.sync(); // offline: nothing lost
      expect(storage.getOutbox(), hasLength(1));
      expect(worker.version, 1);

      worker.offline = false;
      await sync.sync();
      expect(storage.getOutbox(), isEmpty);
      expect(worker.calls.where((c) => c == 'PUT /v1/plan'), hasLength(1));
      expect(
        ((worker.plan!['workouts'] as List).first as Map)['title'],
        'Second',
      );
      expect(storage.getPlanVersion(), 2);
    });

    test('an edit that matches the server copy is not pushed', () async {
      await connect();
      final workout = vm.currentPlan!.workouts.first;
      vm.renameWorkout(workout.id, 'Temp');
      vm.renameWorkout(workout.id, workout.title);
      await sync.sync();
      expect(worker.calls, isNot(contains('PUT /v1/plan')));
      expect(storage.getOutbox(), isEmpty);
    });

    test('sessions are queued by id and uploaded on the next sync', () async {
      await connect();
      worker.offline = true;
      vm.startWorkout();
      _tickFirstSet(vm);
      vm.finishWorkout();
      final log = vm.sessionLogs.single;
      await sync.sync();
      expect(storage.getOutbox().single['id'], log.id);

      worker.offline = false;
      await sync.sync();
      expect(worker.sessions.keys, [log.id]);
      expect(storage.getOutbox(), isEmpty);
    });

    test('outbox survives a restart', () async {
      await connect();
      worker.offline = true;
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'Persisted');
      await sync.sync();
      sync.stop();

      final vm2 = WorkoutViewModel(storageService: storage);
      final sync2 = SyncService(
        api: ApiClient(baseUrl: FakeWorker.baseUrl, client: worker.client),
        storage: storage,
        secrets: secrets,
      );
      sync2.attach(vm2);
      worker.offline = false;
      await sync2.sync();
      expect(
        ((worker.plan!['workouts'] as List).first as Map)['title'],
        'Persisted',
      );
      sync2.stop();
      vm2.dispose();
    });
  });

  group('pull', () {
    test('AI changes become PlanChanges and update the plan', () async {
      await connect();
      final change = worker.aiEdit(
        _renameFirst('Front squat'),
        summary: 'Back squat → Front squat',
      );

      await sync.sync();

      expect(_firstExercise(vm), 'Front squat');
      final latest = vm.latestAiChange!;
      expect(latest.id, change['id']);
      expect(latest.clientName, 'Claude');
      expect(latest.summary, 'Back squat → Front squat');
      expect(latest.before, isNotNull);
      expect(storage.getPlanVersion(), 2);

      // Pulling again does not duplicate it
      await sync.sync();
      expect(vm.planChanges, hasLength(1));
    });

    test('a first plan from create_plan has no before and no undo', () async {
      await connect();
      worker.aiEdit(_renameFirst('Goblet squat'));
      (worker.changes.last)['before'] = null;
      await sync.sync();
      expect(vm.latestAiChange!.before, isNull);
      expect(await vm.undoChange(vm.latestAiChange!.id), isFalse);
      expect(_firstExercise(vm), 'Goblet squat');
    });

    test('a non-AI server change is adopted silently', () async {
      await connect();
      worker.appEdit(_renameFirst('Safety-bar squat'));
      await sync.sync();
      expect(_firstExercise(vm), 'Safety-bar squat');
      expect(vm.latestAiChange, isNull);
      expect(storage.getPlanVersion(), worker.version);
    });

    test('a remote change mid-workout is held until finish', () async {
      await connect();
      vm.startWorkout();
      worker.aiEdit(_renameFirst('Front squat'));

      await sync.sync();
      expect(_firstExercise(vm), 'Back squat');
      expect(vm.pendingRemoteChange, isNotNull);
      expect(vm.isHoldingRemotePlan, isTrue);

      // Local plan edits are blocked during a workout, so the held server plan
      // is not overwritten.
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'Mid-workout');
      expect(vm.currentPlan!.workouts.first.title, isNot('Mid-workout'));
      await sync.sync();
      expect(worker.calls, isNot(contains('PUT /v1/plan')));

      _tickFirstSet(vm);
      vm.finishWorkout();
      expect(_firstExercise(vm), 'Front squat');
      expect(vm.currentPlan!.workouts.first.title, isNot('Mid-workout'));
      expect(vm.takeMessage(), isNull);
      await sync.sync();
      expect(worker.sessions, hasLength(1));
      expect(storage.getOutbox(), isEmpty);
      expect(_firstExerciseOnServer(worker), 'Front squat');
    });

    test('a held change applies quietly when nothing was edited', () async {
      await connect();
      vm.startWorkout();
      worker.aiEdit(_renameFirst('Front squat'));
      await sync.sync();
      _tickFirstSet(vm);
      vm.finishWorkout();
      expect(_firstExercise(vm), 'Front squat');
      expect(vm.takeMessage(), isNull);
    });

    test(
      'leaving the logger applies a held change and resumes pushes',
      () async {
        await connect();
        vm.startWorkout();
        worker.aiEdit(_renameFirst('Front squat'));
        await sync.sync();
        expect(vm.isHoldingRemotePlan, isTrue);

        vm.discardWorkout();

        expect(vm.isWorkoutActive, isFalse);
        expect(vm.isHoldingRemotePlan, isFalse);
        expect(_firstExercise(vm), 'Front squat');
        expect(vm.sessionLogs, isEmpty);

        // Local edits are pushed again
        vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'After discard');
        await sync.sync();
        expect(worker.calls, contains('PUT /v1/plan'));
        expect(
          ((worker.plan!['workouts'] as List).first as Map)['title'],
          'After discard',
        );
      },
    );

    test('older AI markers are cleared without a push or re-adopt', () async {
      await connect();
      worker.aiEdit(_aiRename(0, 'Front squat'));
      await sync.sync();
      worker.aiEdit(_aiRename(1, 'Incline bench'));
      await sync.sync();

      final exercises = vm.currentPlan!.workouts.first.exercises;
      expect(exercises[0].changedByAi, isFalse);
      expect(exercises[0].aiChangeDescription, isNull);
      expect(exercises[1].changedByAi, isTrue);
      expect(vm.latestAiChangeExerciseIds, {exercises[1].id});

      await sync.sync();
      expect(worker.calls, isNot(contains('PUT /v1/plan')));
      expect(vm.currentPlan!.workouts.first.exercises[0].changedByAi, isFalse);
    });

    test('a pull that lands after an undo is ignored', () async {
      await connect();
      worker.aiEdit(_renameFirst('Front squat'));
      await sync.sync();
      final changeId = vm.latestAiChange!.id;

      final gate = Completer<void>();
      worker.changesGate = gate.future;
      final pull = sync.sync(); // answers with the pre-undo plan
      await pumpEventQueue();
      expect(worker.calls.last, 'GET /v1/changes');
      worker.changesGate = null;

      expect(await vm.undoChange(changeId), isTrue);
      final undoneVersion = worker.version;
      gate.complete();
      await pull;

      expect(_firstExercise(vm), 'Back squat');
      expect(storage.getPlanVersion(), undoneVersion);
      expect(vm.latestAiChange, isNull);
    });
  });

  group('conflicts', () {
    test('409 on push adopts the server plan and shows a note', () async {
      await connect();
      worker.appEdit(_renameFirst('Server squat'));
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'Local edit');

      await sync.sync();

      expect(_firstExercise(vm), 'Server squat');
      expect(vm.currentPlan!.workouts.first.title, isNot('Local edit'));
      expect(storage.getPlanVersion(), worker.version);
      expect(storage.getOutbox(), isEmpty);
      expect(vm.takeMessage(), 'Plan updated from server');
    });

    test('409 on push still surfaces the AI change card', () async {
      await connect();
      worker.aiEdit(_renameFirst('Front squat'));
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'Local edit');

      await sync.sync();

      expect(_firstExercise(vm), 'Front squat');
      expect(vm.latestAiChange, isNotNull);
    });

    test('401 forgets the account but keeps local data', () async {
      await connect();
      worker.deviceSecret = 'rotated';
      await sync.sync();
      expect(sync.isRegistered, isFalse);
      expect(vm.hasAccount, isFalse);
      expect(vm.connectedAis, isEmpty);
      expect(vm.currentPlan, isNotNull);
      expect(await secrets.read(SyncService.deviceSecretKey), isNull);
    });
  });

  group('remote undo', () {
    test('undo goes through the server', () async {
      await connect();
      worker.aiEdit(_renameFirst('Front squat'));
      await sync.sync();

      expect(await vm.undoChange(vm.latestAiChange!.id), isTrue);

      expect(_firstExercise(vm), 'Back squat');
      expect(_firstExerciseOnServer(worker), 'Back squat');
      expect(storage.getPlanVersion(), worker.version);
      expect(vm.latestAiChange, isNull);
      expect(worker.changes[1]['undoneAt'], isNotNull);

      // The restored plan is the server copy: nothing to push
      await sync.sync();
      expect(worker.calls, isNot(contains('PUT /v1/plan')));
    });

    test('409 adopts the latest plan and explains why', () async {
      await connect();
      worker.aiEdit(_renameFirst('Front squat'));
      await sync.sync();
      final first = vm.latestAiChange!.id;
      worker.appEdit(_renameFirst('Box squat'));

      expect(await vm.undoChange(first), isFalse);

      expect(_firstExercise(vm), 'Box squat');
      expect(vm.latestAiChange, isNull);
      expect(storage.getPlanVersion(), worker.version);
      expect(vm.takeMessage(), 'Plan changed since — showing latest');
    });

    test('offline undo leaves the change in place', () async {
      await connect();
      worker.aiEdit(_renameFirst('Front squat'));
      await sync.sync();
      worker.offline = true;

      expect(await vm.undoChange(vm.latestAiChange!.id), isFalse);
      expect(_firstExercise(vm), 'Front squat');
      expect(vm.latestAiChange, isNotNull);
      expect(vm.takeMessage(), contains('offline'));
    });
  });

  group('AI connections', () {
    test('list, toggle write, revoke and revoke all hit the server', () async {
      await connect();
      await vm.connectAi(clientName: 'Gemini', canWrite: true);
      worker.tokens.first['lastUsedAt'] = DateTime.now()
          .subtract(const Duration(minutes: 5))
          .toUtc()
          .toIso8601String();

      await vm.refreshConnectedAis();
      expect(vm.connectedAis.map((a) => a.name), ['Claude', 'Gemini']);
      expect(vm.connectedAis.first.lastUsed, '5 min ago');

      final claude = vm.connectedAis.first.id;
      await vm.toggleAiPermission(aiId: claude, isRead: false);
      expect(vm.connectedAis.first.canWrite, isFalse);
      expect(worker.tokens.first['scopes'], ['read']);

      await vm.revokeAi(claude);
      expect(vm.connectedAis.map((a) => a.name), ['Gemini']);
      expect(worker.tokens.first['revoked'], isTrue);

      await vm.revokeAllAis();
      expect(vm.connectedAis, isEmpty);
      expect(worker.tokens.every((t) => t['revoked'] == true), isTrue);

      await vm.refreshConnectedAis();
      expect(vm.connectedAis, isEmpty); // revoked tokens are hidden
    });

    test('lastUsedLabel', () {
      final now = DateTime(2026, 10, 21, 12);
      String label(Duration? ago) => SyncService.lastUsedLabel(
        ago == null ? null : now.subtract(ago),
        now: now,
      );
      expect(label(null), 'never');
      expect(label(const Duration(seconds: 10)), 'just now');
      expect(label(const Duration(minutes: 7)), '7 min ago');
      expect(label(const Duration(hours: 3)), '3 h ago');
      expect(label(const Duration(days: 2)), '2 d ago');
    });
  });

  group('secure storage', () {
    WorkoutViewModel relaunch(List<SyncService> services) {
      final next = WorkoutViewModel(storageService: storage);
      final service = SyncService(
        api: ApiClient(baseUrl: FakeWorker.baseUrl, client: worker.client),
        storage: storage,
        secrets: secrets,
        pushDebounce: const Duration(hours: 1),
      );
      service.attach(next);
      services.add(service);
      return next;
    }

    test('a failed read keeps the account and retries later', () async {
      await connect();
      final userId = storage.getUserId();
      final services = <SyncService>[];
      secrets.failReads = true;
      final vm2 = relaunch(services);

      await services.single.sync();
      expect(vm2.hasAccount, isTrue);
      expect(storage.hasAccount(), isTrue);
      expect(storage.getUserId(), userId);
      expect(services.single.isRegistered, isFalse);

      // No second account while the current one cannot be read
      await expectLater(
        vm2.connectAi(clientName: 'Gemini', canWrite: false),
        throwsA(isA<ApiException>()),
      );
      expect(worker.calls, isNot(contains('POST /v1/register')));

      secrets.failReads = false;
      await services.single.sync();
      expect(services.single.isRegistered, isTrue);
      expect(worker.calls, contains('GET /v1/changes'));
      expect(vm2.hasAccount, isTrue);
      services.single.stop();
      vm2.dispose();
    });

    test('a secret that is really gone drops to no account', () async {
      await connect();
      final services = <SyncService>[];
      secrets.values.clear();
      final vm2 = relaunch(services);

      await services.single.sync();
      expect(vm2.hasAccount, isFalse);
      expect(storage.getUserId(), isNull);

      await vm2.connectAi(clientName: 'Claude', canWrite: true);
      expect(services.single.isRegistered, isTrue);
      expect(worker.calls.where((c) => c == 'POST /v1/register'), hasLength(1));
      services.single.stop();
      vm2.dispose();
    });
  });

  group('delete account', () {
    test('keep data on phone: deletes server account, keeps local', () async {
      await connect();
      vm.startWorkout();
      _tickFirstSet(vm);
      vm.finishWorkout();

      await vm.deleteRemoteAccountOnly();

      expect(worker.accountDeleted, isTrue);
      expect(vm.hasAccount, isFalse);
      expect(vm.connectedAis, isEmpty);
      expect(vm.sessionLogs, hasLength(1));
      expect(storage.getActivePlan(), isNotNull);
      expect(storage.getUserId(), isNull);
      expect(storage.getPlanVersion(), 0);
      expect(storage.getOutbox(), isEmpty);
      expect(secrets.values, isEmpty);
      expect(vm.serverDeleteQueued, isFalse);
    });

    test('offline: queued and sent on the next sync', () async {
      await connect();
      final oldSecret = worker.deviceSecret;
      worker.offline = true;
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'Unsynced');

      await vm.deleteRemoteAccountOnly();

      expect(vm.hasAccount, isFalse);
      expect(vm.serverDeleteQueued, isTrue);
      expect(sync.isRegistered, isFalse);
      expect(await secrets.read(SyncService.deviceSecretKey), isNull);
      expect(await secrets.read(SyncService.pendingDeleteSecretKey), oldSecret);
      // The pending-delete secret is saved before the device secret goes
      expect(
        secrets.writes.indexOf(
          '${SyncService.pendingDeleteSecretKey}=$oldSecret',
        ),
        lessThan(secrets.writes.indexOf('${SyncService.deviceSecretKey}=null')),
      );
      expect(storage.getOutbox().map((o) => o['type']), [
        SyncService.opDeleteAccount,
      ]);
      expect(storage.getUserId(), isNull);

      // Local edits after the delete are not synced
      vm.renameWorkout(vm.currentPlan!.workouts.first.id, 'After delete');
      expect(storage.getOutbox(), hasLength(1));

      worker.offline = false;
      await sync.sync();
      expect(worker.accountDeleted, isTrue);
      expect(secrets.values, isEmpty);
      expect(storage.getOutbox(), isEmpty);
      expect(worker.calls, ['DELETE /v1/account']);
    });

    test('erase everything offline keeps the queued delete', () async {
      await connect();
      worker.offline = true;

      await vm.wipeAllData();

      expect(vm.isOnboardingComplete, isFalse);
      expect(vm.sessionLogs, isEmpty);
      expect(storage.getOutbox().single['type'], SyncService.opDeleteAccount);

      worker.offline = false;
      await sync.sync();
      expect(worker.accountDeleted, isTrue);
      expect(storage.getOutbox(), isEmpty);
    });

    test('erase everything online deletes and wipes', () async {
      await connect();
      await vm.wipeAllData();
      expect(worker.accountDeleted, isTrue);
      expect(secrets.values, isEmpty);
      expect(storage.getUserId(), isNull);
    });
  });

  test('without a server everything is a no-op', () async {
    final offlineSync = SyncService(
      api: null,
      storage: storage,
      secrets: secrets,
    );
    final local = WorkoutViewModel(storageService: storage);
    offlineSync.attach(local);
    expect(local.isServerConfigured, isFalse);
    await offlineSync.start();
    await offlineSync.sync();
    await local.deleteRemoteAccountOnly();
    await expectLater(
      local.connectAi(clientName: 'Claude', canWrite: true),
      throwsStateError,
    );
    local.dispose();
  });

  test('PlanChange.fromJson reads server changes with a null before', () {
    final change = PlanChange.fromJson({
      'id': 'c1',
      'source': 'ai',
      'clientName': 'Claude',
      'summary': 'Created plan',
      'rationale': 'Fresh start',
      'before': null,
      'after': vm.currentPlan!.toJson(),
      'version': 1,
      'createdAt': '2026-10-21T10:00:00.000Z',
      'undoneAt': '2026-10-21T10:05:00.000Z',
    });
    expect(change.before, isNull);
    expect(change.undone, isTrue);
    expect(PlanChange.fromJson(change.toJson()).before, isNull);
  });
}
