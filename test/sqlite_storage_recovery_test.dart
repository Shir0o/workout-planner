import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/sqlite_store.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';
import 'package:workout_planner/ui/views/storage_error_view.dart';

import 'support/sqlite_test_storage.dart';

WorkoutSessionLog _log(int i) {
  final start = DateTime(2026, 1, 1, 7).add(Duration(days: i));
  return WorkoutSessionLog(
    id: 'log-$i',
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: start,
    endTime: start.add(const Duration(hours: 1)),
    durationSeconds: 3600,
    totalVolumeKg: 1000.0 + i,
    totalSets: 1,
    completedSets: [
      CompletedSetLog(
        setId: 'set-$i',
        exerciseId: 'row',
        exerciseName: 'Row',
        setNumber: 1,
        weight: 60,
        reps: 5,
        unit: WeightUnit.kg,
        completedAt: start,
      ),
    ],
  );
}

Map<String, Object> _legacyPrefs(int sessions) => {
  LocalStorageService.keyActivePlan: jsonEncode(
    SeedData.createGalpinFullBodyPlan().toJson(),
  ),
  LocalStorageService.keySessionLogs: [
    for (var i = 0; i < sessions; i++) jsonEncode(_log(i).toJson()),
  ],
};

List<String> _ids(LocalStorageService s) =>
    s.getWorkoutSessionLogs().map((l) => l.id).toList();

/// Collects reported Flutter errors for the rest of the test.
List<FlutterErrorDetails> _captureErrors() {
  final errors = <FlutterErrorDetails>[];
  final previous = FlutterError.onError;
  FlutterError.onError = errors.add;
  addTearDown(() => FlutterError.onError = previous);
  return errors;
}

Future<void> _failOn(
  LocalStorageService s,
  String name,
  String when, {
  String table = 'session_logs',
}) => s.sqlite!.database.execute(
  'CREATE TRIGGER $name $when ON $table '
  "BEGIN SELECT RAISE(ABORT, 'forced failure'); END",
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a failed write', () {
    late String path;
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      path = tempDatabasePath();
      storage = await openSqliteTestStorage(path: path);
      for (var i = 0; i < 3; i++) {
        await storage.saveWorkoutSessionLog(_log(i));
      }
    });

    Future<LocalStorageService> reopen() async {
      await storage.sqlite!.close();
      return openSqliteTestStorage(path: path);
    }

    test('reloads memory from disk, and appends after it persist', () async {
      final errors = _captureErrors();
      final failures = <Object>[];
      storage.writeErrors.listen(failures.add);
      await _failOn(storage, 'no_delete', 'BEFORE DELETE');

      // Queued back to back, like the app does: the replace fails, the
      // append behind it must still land and stay visible.
      final replaced = storage.setWorkoutSessionLogs([_log(9)]);
      final appended = storage.saveWorkoutSessionLog(_log(10));
      expect(await replaced, isFalse);
      expect(await appended, isTrue);
      await pumpEventQueue();

      expect(_ids(storage), ['log-0', 'log-1', 'log-2', 'log-10']);
      expect(failures, hasLength(1));
      expect(errors, isNotEmpty);

      await storage.sqlite!.database.execute('DROP TRIGGER no_delete');
      await storage.saveWorkoutSessionLog(_log(11));
      final after = await reopen();
      expect(_ids(after), ['log-0', 'log-1', 'log-2', 'log-10', 'log-11']);
      expect(await after.getCompletedSetsForExercise('row'), hasLength(5));
    });

    test('of a document restores the value on disk', () async {
      _captureErrors();
      await storage.setOutbox([
        {'seq': 1},
      ]);
      await _failOn(storage, 'no_kv', 'BEFORE UPDATE', table: 'kv');
      await _failOn(storage, 'no_kv_insert', 'BEFORE INSERT', table: 'kv');
      expect(
        await storage.setOutbox([
          {'seq': 2},
        ]),
        isFalse,
      );
      expect(storage.getOutbox(), [
        {'seq': 1},
      ]);
    });

    test('inside atomically rolls back every write in it', () async {
      _captureErrors();
      await storage.setActiveSession(
        ActiveSession(workoutId: 'w', startedAt: DateTime(2026, 3, 1)),
      );
      await _failOn(storage, 'no_kv_delete', 'BEFORE DELETE', table: 'kv');

      storage.atomically(() {
        storage.saveWorkoutSessionLog(_log(5));
        storage.setOutbox([
          {'seq': 5},
        ]);
        storage.clearActiveSession();
      });
      // Applied to memory at once...
      expect(_ids(storage), contains('log-5'));
      await storage.flush();
      await pumpEventQueue();
      // ...and back out together when the transaction fails.
      expect(_ids(storage), ['log-0', 'log-1', 'log-2']);
      expect(storage.getOutbox(), isEmpty);
      expect(storage.getActiveSession(), isNotNull);

      final after = await reopen();
      expect(_ids(after), ['log-0', 'log-1', 'log-2']);
      expect(after.getActiveSession(), isNotNull);
    });
  });

  group('WorkoutViewModel', () {
    test(
      'finishing a workout is one transaction, and a failure is shown',
      () async {
        _captureErrors();
        SharedPreferences.setMockInitialValues({});
        final path = tempDatabasePath();
        var storage = await openSqliteTestStorage(path: path);
        var vm = WorkoutViewModel(
          storageService: storage,
          now: () => DateTime(2026, 5, 4, 7),
        );
        vm.startSuggestedPlan();
        vm.startWorkout();
        final ex = vm.selectedWorkout!.exercises.first;
        vm.toggleSetCompleted(exerciseId: ex.id, setId: ex.sets.first.id);
        await storage.flush();
        await _failOn(storage, 'no_log', 'BEFORE INSERT');

        vm.finishWorkout();
        await storage.flush();
        await pumpEventQueue();

        expect(vm.takeMessage(), "Couldn't save your last change");
        expect(vm.sessionLogs, isEmpty);
        // The active session was not cleared without its log.
        expect(storage.getActiveSession(), isNotNull);
        vm.dispose();

        await storage.sqlite!.close();
        storage = await openSqliteTestStorage(path: path);
        vm = WorkoutViewModel(
          storageService: storage,
          now: () => DateTime(2026, 5, 4, 8),
        );
        addTearDown(vm.dispose);
        expect(storage.getWorkoutSessionLogs(), isEmpty);
        expect(vm.hasActiveSession, isTrue);
      },
    );
  });

  group('the migrated flag', () {
    test('survives a wipe, so a later launch never re-imports', () async {
      SharedPreferences.setMockInitialValues(_legacyPrefs(3));
      final prefs = await SharedPreferences.getInstance();
      final path = tempDatabasePath();
      final storage = await openSqliteTestStorage(path: path);
      expect(await storage.wipeData(), isTrue);

      expect(prefs.getKeys(), {LocalStorageService.keySqliteMigrated});
      expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isTrue);
      await storage.sqlite!.close();

      final after = await openSqliteTestStorage(path: path);
      expect(after.usesSqlite, isTrue);
      expect(after.getWorkoutSessionLogs(), isEmpty);
      expect(after.getActivePlan(), isNull);
    });

    test('a kill between marker and flag, then a fallback launch: its prefs '
        'writes are imported next time', () async {
      SharedPreferences.setMockInitialValues(_legacyPrefs(3));
      final prefs = await SharedPreferences.getInstance();
      final path = tempDatabasePath();

      // Import and marker done; killed before the flag.
      final store = await SqliteStore.open(
        factory: testDatabaseFactory(),
        path: path,
      );
      await store.importLegacy(
        values: LocalStorageService.legacyDocuments(prefs),
        sessionLogs: prefs.getStringList(LocalStorageService.keySessionLogs)!,
      );
      expect(store.legacyImported, isTrue);
      await store.close();

      // A launch where SQLite failed to open ran on prefs.
      final fallback = LocalStorageService(prefs);
      await fallback.saveWorkoutSessionLog(_log(7));
      await fallback.setActivePlan(
        SeedData.createGalpinFullBodyPlan().copyWith(name: 'Fallback edit'),
      );

      final storage = await openSqliteTestStorage(path: path);
      expect(storage.usesSqlite, isTrue);
      expect(_ids(storage), ['log-0', 'log-1', 'log-2', 'log-7']);
      expect(storage.getActivePlan()!.name, 'Fallback edit');
      expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isTrue);
      expect(prefs.getStringList(LocalStorageService.keySessionLogs), isNull);
    });

    test('if it cannot be written, the launch stays on prefs', () async {
      SharedPreferences.setMockInitialValues(_legacyPrefs(2));
      final prefs = await SharedPreferences.getInstance();
      final storage = await LocalStorageService.open(
        prefs,
        databaseFactory: testDatabaseFactory(),
        path: tempDatabasePath(),
        writeMigratedFlag: (_) async => false,
      );
      expect(storage.usesSqlite, isFalse);
      expect(_ids(storage), ['log-0', 'log-1']);
      expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isNull);
    });

    test('set but the database is gone: reported, older copy restored then removed', () async {
      SharedPreferences.setMockInitialValues(_legacyPrefs(2));
      final prefs = await SharedPreferences.getInstance();
      final path = tempDatabasePath();
      // An install migrated on the previous release: marker and flag are
      // set, and the older prefs copy is still present.
      final store = await SqliteStore.open(
        factory: testDatabaseFactory(),
        path: path,
      );
      await store.importLegacy(
        values: LocalStorageService.legacyDocuments(prefs),
        sessionLogs: prefs.getStringList(LocalStorageService.keySessionLogs)!,
      );
      await store.close();
      await prefs.setBool(LocalStorageService.keySqliteMigrated, true);
      File(path).deleteSync();

      final errors = _captureErrors();
      final storage = await openSqliteTestStorage(path: path);
      expect(storage.restoredFromLegacyCopy, isTrue);
      expect(
        errors.map((e) => e.exception.toString()).join(),
        contains('missing'),
      );
      expect(_ids(storage), ['log-0', 'log-1']);
      expect(prefs.getStringList(LocalStorageService.keySessionLogs), isNull);

      final vm = WorkoutViewModel(storageService: storage);
      addTearDown(vm.dispose);
      expect(vm.takeMessage(), contains('older copy'));
      expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isTrue);
    });

    test(
      'set but the database is gone and no old copy: reported, opens empty',
      () async {
        SharedPreferences.setMockInitialValues(_legacyPrefs(2));
        final prefs = await SharedPreferences.getInstance();
        final path = tempDatabasePath();
        var storage = await openSqliteTestStorage(path: path);
        await storage.saveWorkoutSessionLog(_log(5));
        await storage.sqlite!.close();
        File(path).deleteSync();

        final errors = _captureErrors();
        storage = await openSqliteTestStorage(path: path);
        expect(storage.restoredFromLegacyCopy, isFalse);
        expect(
          errors.map((e) => e.exception.toString()).join(),
          contains('missing'),
        );
        expect(_ids(storage), isEmpty);
        expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isTrue);
      },
    );
  });

  group('legacy import', () {
    test(
      'a failed verification keeps the launch on prefs, then retries',
      () async {
        SharedPreferences.setMockInitialValues(_legacyPrefs(3));
        final prefs = await SharedPreferences.getInstance();
        final path = tempDatabasePath();
        final store = await SqliteStore.open(
          factory: testDatabaseFactory(),
          path: path,
        );
        // Corrupts what the import writes, so the read-back does not match.
        await store.database.execute(
          'CREATE TRIGGER corrupt AFTER INSERT ON session_logs '
          "BEGIN UPDATE session_logs SET json = '{}' "
          'WHERE position = NEW.position; END',
        );
        await store.close();

        final errors = _captureErrors();
        final fallback = await LocalStorageService.open(
          prefs,
          databaseFactory: testDatabaseFactory(),
          path: path,
        );
        expect(fallback.usesSqlite, isFalse);
        expect(_ids(fallback), ['log-0', 'log-1', 'log-2']);
        expect(errors.single.exception, isA<LegacyImportException>());
        expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isNull);

        final fixed = await SqliteStore.open(
          factory: testDatabaseFactory(),
          path: path,
        );
        await fixed.database.execute('DROP TRIGGER corrupt');
        await fixed.close();
        final storage = await openSqliteTestStorage(path: path);
        expect(storage.usesSqlite, isTrue);
        expect(_ids(storage), ['log-0', 'log-1', 'log-2']);
      },
    );

    test('keeps malformed old entries verbatim in legacy_skipped', () async {
      SharedPreferences.setMockInitialValues({
        LocalStorageService.keySessionLogs: [
          jsonEncode(_log(0).toJson()),
          '{not json',
        ],
      });
      final storage = await openSqliteTestStorage();
      final rows = await storage.sqlite!.database.query('legacy_skipped');
      expect(rows.single['raw'], '{not json');
      expect(_ids(storage), ['log-0']);
    });
  });

  testWidgets('the storage error screen retries', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      StorageErrorApp(
        onRetry: () async {
          retries++;
        },
      ),
    );
    expect(find.byKey(const Key('storage-error-title')), findsOneWidget);
    await tester.tap(find.byKey(const Key('storage-error-retry')));
    await tester.pump();
    expect(retries, 1);
  });
}
