import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:workout_planner/data/services/local_storage_service.dart';
import 'package:workout_planner/data/services/sqlite_store.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';
import 'package:workout_planner/ui/view_models/workout_view_model.dart';

import 'support/sqlite_test_storage.dart';

const _exercises = ['back-squat', 'bench-press', 'row'];

WorkoutSessionLog _log(int i, {int setsPerExercise = 2, String? id}) {
  final start = DateTime(2026, 1, 1, 7).add(Duration(days: i));
  final sets = <CompletedSetLog>[];
  for (final exercise in _exercises) {
    for (var n = 1; n <= setsPerExercise; n++) {
      sets.add(
        CompletedSetLog(
          setId: '$exercise-$i-$n',
          exerciseId: exercise,
          exerciseName: exercise,
          setNumber: n,
          weight: 60.0 + i,
          reps: 5,
          unit: WeightUnit.kg,
          completedAt: start.add(Duration(minutes: sets.length * 3)),
        ),
      );
    }
  }
  return WorkoutSessionLog(
    id: id ?? 'log-$i',
    workoutKey: i.isEven ? 'A' : 'B',
    workoutTitle: i.isEven ? 'Workout A' : 'Workout B',
    startTime: start,
    endTime: start.add(const Duration(hours: 1)),
    durationSeconds: 3600,
    totalVolumeKg: 1000.0 + i,
    totalSets: sets.length,
    completedSets: sets,
  );
}

String _encode(Object? o) => jsonEncode(o);

/// What an install on the shared_preferences store looks like.
Map<String, Object> _legacyPrefs({int sessions = 3}) {
  final plan = SeedData.createGalpinFullBodyPlan();
  final other = plan.copyWith(id: 'plan-old', name: 'Old plan');
  return {
    LocalStorageService.keyUnit: 'lb',
    LocalStorageService.keyOnboardingComplete: true,
    LocalStorageService.keyActivePlan: _encode(plan.toJson()),
    LocalStorageService.keyOtherPlans: [_encode(other.toJson())],
    LocalStorageService.keyPlanStartedAt: DateTime(
      2026,
      1,
      1,
    ).toIso8601String(),
    LocalStorageService.keyActiveSession: _encode(
      ActiveSession(
        workoutId: plan.workouts.first.id,
        startedAt: DateTime(2026, 2, 1, 7),
      ).toJson(),
    ),
    LocalStorageService.keySessionLogs: [
      for (var i = 0; i < sessions; i++) _encode(_log(i).toJson()),
    ],
    LocalStorageService.keySessionTombstones: ['gone-1', 'gone-2'],
    LocalStorageService.keyOutbox: [
      _encode({'seq': 1, 'type': 'put_session', 'id': 'log-0'}),
    ],
    LocalStorageService.keyPendingPlanChangeId: 'chg-9',
    LocalStorageService.keyUserId: 'user-1',
  };
}

/// Everything a caller can read, as JSON, to compare two stores.
Map<String, Object?> _snapshot(LocalStorageService s) => {
  'unit': s.getUnit().name,
  'onboarding': s.isOnboardingComplete(),
  'activePlan': s.getActivePlan()?.toJson(),
  'otherPlans': s.getOtherPlans().map((p) => p.toJson()).toList(),
  'planStartedAt': s.getPlanStartedAt()?.toIso8601String(),
  'activeSession': s.getActiveSession()?.toJson(),
  'logs': s.getWorkoutSessionLogs().map((l) => l.toJson()).toList(),
  'tombstones': s.getSessionTombstones(),
  'outbox': s.getOutbox(),
  'planChanges': s.getPlanChanges().map((c) => c.toJson()).toList(),
  'pendingChange': s.getPendingPlanChangeId(),
  'userId': s.getUserId(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('one-time migration from shared_preferences', () {
    test('a fresh install opens on SQLite with nothing to import', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await openSqliteTestStorage();

      expect(storage.usesSqlite, isTrue);
      expect(storage.sqlite!.legacyImported, isTrue);
      expect(storage.getWorkoutSessionLogs(), isEmpty);
      expect(storage.getActivePlan(), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isTrue);
    });

    test(
      'copies every document and session, then removes the old copy',
      () async {
        SharedPreferences.setMockInitialValues(_legacyPrefs());
        final prefs = await SharedPreferences.getInstance();
        final expected = _snapshot(LocalStorageService(prefs));

        final storage = await openSqliteTestStorage();

        expect(storage.usesSqlite, isTrue);
        expect(_snapshot(storage), expected);
        expect(storage.getWorkoutSessionLogs(), hasLength(3));
        expect(storage.getActiveSession(), isNotNull);
        // The migrated documents and logs are gone from shared_preferences;
        // small settings and the migration flag stay.
        for (final key in [
          LocalStorageService.keySessionLogs,
          ...LocalStorageService.sqliteKeys,
        ]) {
          expect(prefs.getKeys(), isNot(contains(key)), reason: key);
        }
        expect(prefs.getString(LocalStorageService.keyUnit), 'lb');
        expect(
          prefs.getBool(LocalStorageService.keyOnboardingComplete),
          isTrue,
        );
        expect(prefs.getString(LocalStorageService.keyUserId), 'user-1');
        expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isTrue);

        final rows = await storage.sqlite!.database.query('meta');
        final marker = jsonDecode(rows.single['value'] as String) as Map;
        expect(marker['sessions'], 3);
        expect(marker['skippedSessions'], 0);
      },
    );

    test('an already migrated install removes leftover legacy keys', () async {
      SharedPreferences.setMockInitialValues({});
      final path = tempDatabasePath();
      final first = await openSqliteTestStorage(path: path);
      await first.saveWorkoutSessionLog(_log(0));
      await first.sqlite!.close();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(LocalStorageService.keyActivePlan, 'old-plan');
      await prefs.setStringList(LocalStorageService.keySessionLogs, [
        _encode(_log(1).toJson()),
      ]);

      final again = await openSqliteTestStorage(path: path);
      expect(prefs.getString(LocalStorageService.keyActivePlan), isNull);
      expect(prefs.getStringList(LocalStorageService.keySessionLogs), isNull);
      // The leftover copy was not imported.
      expect(again.getWorkoutSessionLogs().map((l) => l.id), ['log-0']);
    });

    test('reopening does not import again', () async {
      SharedPreferences.setMockInitialValues(_legacyPrefs());
      final path = tempDatabasePath();
      final first = await openSqliteTestStorage(path: path);
      await first.saveWorkoutSessionLog(_log(10));
      await first.setActivePlan(
        SeedData.createGalpinFullBodyPlan().copyWith(name: 'Edited'),
      );
      await first.sqlite!.close();

      // Changes to the old copy after the migration must not come back.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(LocalStorageService.keySessionLogs, []);
      await prefs.remove(LocalStorageService.keyActivePlan);

      final second = await openSqliteTestStorage(path: path);
      expect(second.getWorkoutSessionLogs().map((l) => l.id), [
        'log-0',
        'log-1',
        'log-2',
        'log-10',
      ]);
      expect(second.getActivePlan()!.name, 'Edited');
      expect(await second.sqlite!.database.query('meta'), hasLength(1));
    });

    for (final step in LegacyImportStep.values) {
      test(
        'a kill at "${step.name}" loses nothing and the retry completes',
        () async {
          SharedPreferences.setMockInitialValues(_legacyPrefs(sessions: 5));
          final prefs = await SharedPreferences.getInstance();
          final expected = _snapshot(LocalStorageService(prefs));
          final path = tempDatabasePath();

          final store = await SqliteStore.open(
            factory: testDatabaseFactory(),
            path: path,
          );
          await expectLater(
            store.importLegacy(
              values: LocalStorageService.legacyDocuments(prefs),
              sessionLogs: prefs.getStringList(
                LocalStorageService.keySessionLogs,
              )!,
              onStep: (s) {
                if (s == step) throw const _Killed();
              },
            ),
            throwsA(isA<_Killed>()),
          );
          if (step == LegacyImportStep.rowsWritten) {
            // The transaction rolled back.
            expect(await store.database.query('session_logs'), isEmpty);
            expect(await store.database.query('kv'), isEmpty);
          }
          expect(await store.database.query('meta'), isEmpty);
          await store.close();

          // The old store is untouched and still the source of truth.
          expect(_snapshot(LocalStorageService(prefs)), expected);
          expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isNull);

          final storage = await openSqliteTestStorage(path: path);
          expect(storage.usesSqlite, isTrue);
          expect(_snapshot(storage), expected);
          expect(
            await storage.sqlite!.database.query('session_logs'),
            hasLength(5),
          );
          expect(
            await storage.sqlite!.database.query('session_sets'),
            hasLength(5 * 6),
          );
        },
      );
    }

    test(
      'a kill after the marker but before the prefs flag is repaired',
      () async {
        SharedPreferences.setMockInitialValues(_legacyPrefs());
        final prefs = await SharedPreferences.getInstance();
        final path = tempDatabasePath();
        final storage = await openSqliteTestStorage(path: path);
        await storage.sqlite!.close();
        await prefs.remove(LocalStorageService.keySqliteMigrated);

        final again = await openSqliteTestStorage(path: path);
        expect(again.getWorkoutSessionLogs(), hasLength(3));
        expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isTrue);
      },
    );

    test(
      'malformed old entries are skipped, counted and kept in legacy_skipped',
      () async {
        final legacy = _legacyPrefs();
        legacy[LocalStorageService.keySessionLogs] = [
          _encode(_log(0).toJson()),
          '{not json',
          _encode({'id': 'missing-fields'}),
          _encode(_log(1).toJson()),
        ];
        SharedPreferences.setMockInitialValues(legacy);
        final storage = await openSqliteTestStorage();

        expect(storage.getWorkoutSessionLogs().map((l) => l.id), [
          'log-0',
          'log-1',
        ]);
        final rows = await storage.sqlite!.database.query('meta');
        expect(
          (jsonDecode(rows.single['value'] as String)
              as Map)['skippedSessions'],
          2,
        );
        final skipped = await storage.sqlite!.database.query('legacy_skipped');
        expect(skipped.map((r) => r['raw']), contains('{not json'));
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getStringList(LocalStorageService.keySessionLogs), isNull);
      },
    );

    test(
      'if SQLite cannot open before migrating, the old store is used',
      () async {
        SharedPreferences.setMockInitialValues(_legacyPrefs());
        final prefs = await SharedPreferences.getInstance();
        // A folder where the database file should be: opening fails.
        final path = tempDatabasePath();
        Directory(path).createSync(recursive: true);

        final errors = <FlutterErrorDetails>[];
        final previous = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = previous);

        final storage = await LocalStorageService.open(
          prefs,
          databaseFactory: testDatabaseFactory(),
          path: path,
        );
        expect(storage.usesSqlite, isFalse);
        expect(storage.getWorkoutSessionLogs(), hasLength(3));
        expect(errors, isNotEmpty);
        expect(prefs.getBool(LocalStorageService.keySqliteMigrated), isNull);
        // Still the source of truth: the fallback launch keeps its data.
        expect(
          prefs.getStringList(LocalStorageService.keySessionLogs),
          hasLength(3),
        );
      },
    );

    test(
      'once migrated, a SQLite failure is not hidden by the old copy',
      () async {
        SharedPreferences.setMockInitialValues({
          ..._legacyPrefs(),
          LocalStorageService.keySqliteMigrated: true,
        });
        final prefs = await SharedPreferences.getInstance();
        final path = tempDatabasePath();
        Directory(path).createSync(recursive: true);

        final previous = FlutterError.onError;
        FlutterError.onError = (_) {};
        addTearDown(() => FlutterError.onError = previous);

        await expectLater(
          LocalStorageService.open(
            prefs,
            databaseFactory: testDatabaseFactory(),
            path: path,
          ),
          throwsA(anything),
        );
      },
    );
  });

  group('CRUD on SQLite', () {
    late String path;
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      path = tempDatabasePath();
      storage = await openSqliteTestStorage(path: path);
    });

    Future<LocalStorageService> reopen() async {
      await storage.sqlite!.close();
      return openSqliteTestStorage(path: path);
    }

    test(
      'session logs: append, update, delete, replace survive a reopen',
      () async {
        for (var i = 0; i < 4; i++) {
          storage.saveWorkoutSessionLog(_log(i)); // not awaited, like the app
        }
        final edited = WorkoutSessionLog.fromJson({
          ..._log(1).toJson(),
          'workoutTitle': 'Edited',
          'completedSets': <Object>[],
          'totalSets': 0,
        });
        storage.updateWorkoutSessionLog(edited);
        storage.deleteWorkoutSessionLog('log-2');
        expect(storage.getWorkoutSessionLogs().map((l) => l.id), [
          'log-0',
          'log-1',
          'log-3',
        ]);

        var after = await reopen();
        expect(after.getWorkoutSessionLogs().map((l) => l.id), [
          'log-0',
          'log-1',
          'log-3',
        ]);
        expect(after.getWorkoutSessionLogs()[1].workoutTitle, 'Edited');
        expect(await after.getCompletedSetsForExercise('row'), hasLength(4));

        await after.setWorkoutSessionLogs([_log(9), _log(8)]);
        after.saveWorkoutSessionLog(_log(7));
        storage = after;
        after = await reopen();
        expect(after.getWorkoutSessionLogs().map((l) => l.id), [
          'log-9',
          'log-8',
          'log-7',
        ]);
        expect(
          await after.sqlite!.database.query('session_sets'),
          hasLength(3 * 6),
        );
      },
    );

    test('duplicate ids behave as before: update and delete hit all', () async {
      await storage.saveWorkoutSessionLog(_log(0));
      await storage.saveWorkoutSessionLog(_log(1, id: 'log-0'));
      await storage.updateWorkoutSessionLog(_log(5, id: 'log-0'));
      expect(storage.getWorkoutSessionLogs().map((l) => l.totalVolumeKg), [
        1005.0,
        1005.0,
      ]);
      await storage.deleteWorkoutSessionLog('log-0');
      expect(storage.getWorkoutSessionLogs(), isEmpty);
      expect(await storage.sqlite!.database.query('session_sets'), isEmpty);
    });

    test(
      'documents: plans, active session, outbox, tombstones, changes',
      () async {
        final plan = SeedData.createGalpinFullBodyPlan();
        storage.setActivePlan(plan);
        storage.setOtherPlans([plan.copyWith(id: 'p2')]);
        storage.setActiveSession(
          ActiveSession(workoutId: 'w', startedAt: DateTime(2026, 3, 1)),
        );
        storage.setOutbox([
          {'seq': 1, 'type': 'x'},
        ]);
        storage.addSessionTombstone('t1');
        storage.setPendingPlanChangeId('c1');

        var after = await reopen();
        expect(after.getActivePlan()!.toJson(), plan.toJson());
        expect(after.getOtherPlans().single.id, 'p2');
        expect(after.getActiveSession()!.workoutId, 'w');
        expect(after.getOutbox(), [
          {'seq': 1, 'type': 'x'},
        ]);
        expect(after.getSessionTombstones(), ['t1']);
        expect(after.getPendingPlanChangeId(), 'c1');

        // Returned lists are copies callers may change.
        after.getOutbox().clear();
        expect(after.getOutbox(), hasLength(1));

        after.clearActiveSession();
        after.setOutbox([]);
        after.removeSessionTombstone('t1');
        after.setPendingPlanChangeId(null);
        storage = after;
        after = await reopen();
        expect(after.getActiveSession(), isNull);
        expect(after.getOutbox(), isEmpty);
        expect(after.getSessionTombstones(), isEmpty);
        expect(after.getPendingPlanChangeId(), isNull);
        // Plans plus the (now empty) tombstone list, as shared_preferences kept it.
        expect(await after.sqlite!.database.query('kv'), hasLength(3));
      },
    );

    test('documents do not go to shared_preferences', () async {
      await storage.setActivePlan(SeedData.createGalpinFullBodyPlan());
      await storage.saveWorkoutSessionLog(_log(0));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LocalStorageService.keyActivePlan), isNull);
      expect(prefs.getStringList(LocalStorageService.keySessionLogs), isNull);
    });

    test(
      'clearAll wipes SQLite and prefs, and nothing is re-imported',
      () async {
        await storage.saveWorkoutSessionLog(_log(0));
        await storage.setActivePlan(SeedData.createGalpinFullBodyPlan());
        await storage.setUnit(WeightUnit.lb);
        expect(await storage.wipeData(), isTrue);
        expect(storage.getWorkoutSessionLogs(), isEmpty);
        expect(storage.getActivePlan(), isNull);
        expect(storage.getUnit(), WeightUnit.kg);

        final after = await reopen();
        expect(after.getWorkoutSessionLogs(), isEmpty);
        expect(after.getActivePlan(), isNull);
        expect(await after.sqlite!.database.query('session_sets'), isEmpty);
      },
    );
  });

  group('indexed queries', () {
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      storage = await openSqliteTestStorage();
      await storage.setWorkoutSessionLogs([
        for (var i = 0; i < 30; i++) _log(i),
      ]);
    });

    test('history by date range', () async {
      final logs = await storage.getWorkoutSessionLogsBetween(
        DateTime(2026, 1, 10),
        DateTime(2026, 1, 15),
      );
      expect(logs.map((l) => l.id), [
        'log-9',
        'log-10',
        'log-11',
        'log-12',
        'log-13',
      ]);
    });

    test('per-exercise history', () async {
      final sets = await storage.getCompletedSetsForExercise('bench-press');
      expect(sets, hasLength(60));
      expect(sets.first.setId, 'bench-press-0-1');
      expect(sets.last.setId, 'bench-press-29-2');
    });

    test('the prefs store answers the same queries the same way', () async {
      final prefs = LocalStorageService(await SharedPreferences.getInstance());
      await prefs.setWorkoutSessionLogs([for (var i = 0; i < 30; i++) _log(i)]);
      final from = DateTime(2026, 1, 10);
      final to = DateTime(2026, 1, 15);
      expect(
        (await prefs.getWorkoutSessionLogsBetween(from, to)).map((l) => l.id),
        (await storage.getWorkoutSessionLogsBetween(from, to)).map((l) => l.id),
      );
      expect(
        (await prefs.getCompletedSetsForExercise('row')).map((s) => s.setId),
        (await storage.getCompletedSetsForExercise('row')).map((s) => s.setId),
      );
    });

    test('both queries use an index', () async {
      final db = storage.sqlite!.database;
      Future<String> plan(String sql, List<Object> args) async =>
          (await db.rawQuery(
            'EXPLAIN QUERY PLAN $sql',
            args,
          )).map((r) => r['detail']).join(' ');
      expect(
        await plan(
          'SELECT json FROM session_logs WHERE start_time >= ? AND start_time < ?',
          [0, 1],
        ),
        contains('idx_session_logs_start'),
      );
      expect(
        await plan('SELECT * FROM session_sets WHERE exercise_id = ?', ['row']),
        contains('idx_session_sets_exercise'),
      );
    });
  });

  group('large history', () {
    test(
      '600 sessions migrate, and a set saves without rewriting history',
      () async {
        SharedPreferences.setMockInitialValues(_legacyPrefs(sessions: 600));
        final path = tempDatabasePath();
        var storage = await openSqliteTestStorage(path: path);
        expect(storage.getWorkoutSessionLogs(), hasLength(600));
        expect(
          await storage.sqlite!.database.query('session_sets'),
          hasLength(600 * 6),
        );

        // Saving a logged set: the caller (the UI thread) only updates the
        // in-memory copy and queues the write, and the write changes one
        // row however long the history is. Commit time depends on the disk,
        // so it is not timed here.
        final db = storage.sqlite!.database;
        Future<int> changes() async =>
            Sqflite.firstIntValue(await db.rawQuery('SELECT total_changes()'))!;
        final timings = <int>[];
        for (var i = 0; i < 21; i++) {
          final before = await changes();
          final sw = Stopwatch()..start();
          final write = storage.setActiveSession(
            ActiveSession(
              workoutId: 'w',
              startedAt: DateTime(2026, 9, 1),
              restElapsedSeconds: i,
            ),
          );
          timings.add(sw.elapsedMicroseconds);
          expect(await write, isTrue);
          expect(await changes() - before, 1);
        }
        timings.sort();
        // Median well under one 60 fps frame.
        expect(timings[timings.length ~/ 2], lessThan(16000));
        expect(storage.getActiveSession()!.restElapsedSeconds, 20);

        // Finishing a workout adds its own rows only (1 session + 6 sets).
        final before = await changes();
        expect(await storage.saveWorkoutSessionLog(_log(600)), isTrue);
        expect(await changes() - before, 7);

        await storage.sqlite!.close();
        storage = await openSqliteTestStorage(path: path);
        expect(storage.getWorkoutSessionLogs(), hasLength(601));
        expect(storage.getWorkoutSessionLogs().last.id, 'log-600');
      },
    );
  });

  group('WorkoutViewModel on SQLite', () {
    test(
      'a finished workout persists across a restart, on the injected clock',
      () async {
        SharedPreferences.setMockInitialValues({});
        final path = tempDatabasePath();
        var now = DateTime(2026, 5, 4, 7, 30);
        var storage = await openSqliteTestStorage(path: path);
        var vm = WorkoutViewModel(storageService: storage, now: () => now);
        vm.startSuggestedPlan();
        vm.startWorkout();
        final exercise = vm.selectedWorkout!.exercises.first;
        vm.toggleSetCompleted(
          exerciseId: exercise.id,
          setId: exercise.sets.first.id,
        );
        expect(storage.getActiveSession(), isNotNull);
        now = now.add(const Duration(minutes: 40));
        vm.finishWorkout();
        vm.dispose();
        await storage.sqlite!.flush();
        await storage.sqlite!.close();

        storage = await openSqliteTestStorage(path: path);
        vm = WorkoutViewModel(storageService: storage, now: () => now);
        addTearDown(vm.dispose);
        final logs = storage.getWorkoutSessionLogs();
        expect(logs, hasLength(1));
        expect(logs.single.endTime, DateTime(2026, 5, 4, 8, 10));
        expect(storage.getActiveSession(), isNull);
        expect(vm.hasActiveSession, isFalse);
        expect(
          await storage.getCompletedSetsForExercise(exercise.id),
          hasLength(1),
        );
      },
    );
  });
}

class _Killed implements Exception {
  const _Killed();
}
