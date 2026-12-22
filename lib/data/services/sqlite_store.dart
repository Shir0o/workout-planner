import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/models/models.dart';

/// Thrown when a copy of the old shared_preferences data does not read back
/// exactly as written. The old data stays the source of truth.
class LegacyImportException implements Exception {
  final String message;
  const LegacyImportException(this.message);

  @override
  String toString() => 'LegacyImportException: $message';
}

/// Points in [SqliteStore.importLegacy] where tests can stop the import to
/// act out the app being killed.
enum LegacyImportStep {
  /// Rows are written but the transaction has not committed.
  rowsWritten,

  /// The transaction committed; nothing is verified yet.
  committed,

  /// Read-back matched; the migrated marker is not written yet.
  verified,
}

/// SQLite storage for session history and the larger JSON documents (plans,
/// active session, sync outbox). Reads are served from an in-memory copy
/// loaded at open, so callers keep synchronous getters. Every write updates
/// that copy at once and queues one transaction; transactions run in call
/// order. If one fails, the copy is reloaded from disk (and the writes still
/// queued are applied to it again), so memory never drifts from disk, and the
/// failure is sent to [writeErrors].
///
/// Schema (version [schemaVersion]):
/// - `session_logs`: one row per finished session, in list order
///   (`position`), with the log's JSON as written.
/// - `session_sets`: one row per completed set, for per-exercise history.
/// - `kv`: JSON documents by key (same keys as the old shared_preferences).
/// - `meta`: store bookkeeping, e.g. when the legacy import finished.
/// - `legacy_skipped`: old session entries that could not be parsed, kept
///   verbatim.
class SqliteStore {
  static const String fileName = 'workout_planner.db';
  static const int schemaVersion = 1;

  /// Marker written to `meta` once the legacy import is verified.
  static const String metaLegacyImport = 'legacy_prefs_import_v1';

  /// Migrations by target version. Append new versions; never edit old ones.
  static const Map<int, List<String>> migrations = {
    1: [
      '''
      CREATE TABLE session_logs (
        position INTEGER PRIMARY KEY,
        id TEXT NOT NULL,
        workout_key TEXT NOT NULL,
        start_time INTEGER NOT NULL,
        end_time INTEGER NOT NULL,
        json TEXT NOT NULL
      )''',
      'CREATE INDEX idx_session_logs_id ON session_logs (id)',
      'CREATE INDEX idx_session_logs_start ON session_logs (start_time)',
      '''
      CREATE TABLE session_sets (
        log_position INTEGER NOT NULL,
        set_id TEXT NOT NULL,
        exercise_id TEXT NOT NULL,
        exercise_name TEXT NOT NULL,
        set_number INTEGER NOT NULL,
        weight REAL NOT NULL,
        reps INTEGER NOT NULL,
        unit TEXT NOT NULL,
        completed_at INTEGER NOT NULL
      )''',
      'CREATE INDEX idx_session_sets_log ON session_sets (log_position)',
      'CREATE INDEX idx_session_sets_exercise '
          'ON session_sets (exercise_id, completed_at)',
      'CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      'CREATE TABLE legacy_skipped (key TEXT NOT NULL, raw TEXT NOT NULL)',
    ],
  };

  final Database _db;
  final DateTime Function() _now;

  final Map<String, String> _kv = {};
  final List<_LogRow> _logs = [];
  bool _legacyImported = false;

  /// Writes applied to memory whose transaction has not finished, in order.
  final List<_Op> _pending = [];
  Future<void> _tail = Future.value();

  /// Set while [atomically] collects writes into one transaction.
  List<_Op>? _batch;

  final StreamController<Object> _writeErrors =
      StreamController<Object>.broadcast();

  SqliteStore._(this._db, this._now);

  /// Opens (and creates or upgrades) the database at [path]. A relative path
  /// is placed in the platform's databases folder.
  static Future<SqliteStore> open({
    DatabaseFactory? factory,
    String path = fileName,
    DateTime Function()? now,
  }) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (db, version) => migrate(db, 0, version),
        onUpgrade: migrate,
      ),
    );
    await db.execute('PRAGMA secure_delete = ON');
    final store = SqliteStore._(db, now ?? DateTime.now);
    await store._load();
    return store;
  }

  /// Runs the migrations after [from] up to and including [to].
  @visibleForTesting
  static Future<void> migrate(Database db, int from, int to) async {
    for (var version = from + 1; version <= to; version++) {
      for (final statement in migrations[version] ?? const <String>[]) {
        await db.execute(statement);
      }
    }
  }

  Future<void> _load() async {
    final kv = <String, String>{
      for (final row in await _db.query('kv'))
        row['key'] as String: row['value'] as String,
    };
    final rows = await _db.query(
      'session_logs',
      columns: ['id', 'json'],
      orderBy: 'position',
    );
    final marker = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: [metaLegacyImport],
    );
    _kv
      ..clear()
      ..addAll(kv);
    _logs
      ..clear()
      ..addAll([
        for (final row in rows)
          _LogRow(row['id'] as String, row['json'] as String),
      ]);
    _legacyImported = marker.isNotEmpty;
  }

  @visibleForTesting
  Database get database => _db;

  Future<void> close() async {
    await _tail;
    await _writeErrors.close();
    await _db.close();
  }

  /// Failed writes (after memory was reloaded from disk).
  Stream<Object> get writeErrors => _writeErrors.stream;

  /// Completes once every write issued so far has finished.
  Future<void> flush() => _tail;

  /// Runs [body] and commits every write it issues as one transaction: all
  /// of them reach disk or none do. [body] must issue its writes
  /// synchronously.
  void atomically(void Function() body) {
    if (_batch != null) return body();
    final ops = _batch = <_Op>[];
    try {
      body();
    } finally {
      _batch = null;
      if (ops.isNotEmpty) _enqueue(ops);
    }
  }

  /// Applies [memory] now and queues [disk]. Returns false (and reports the
  /// error) if the transaction fails, like shared_preferences does.
  Future<bool> _write(
    void Function() memory,
    Future<void> Function(Transaction txn) disk, {
    Future<void> Function(Database db)? afterCommit,
  }) {
    memory();
    final op = _Op(memory, disk, afterCommit);
    final batch = _batch;
    if (batch != null) {
      batch.add(op);
    } else {
      _enqueue([op]);
    }
    return op.done.future;
  }

  void _enqueue(List<_Op> ops) {
    _pending.addAll(ops);
    _tail = _tail.then((_) => _run(ops));
  }

  Future<void> _run(List<_Op> ops) async {
    Object? error;
    StackTrace? stack;
    try {
      await _db.transaction((txn) async {
        for (final op in ops) {
          await op.disk(txn);
        }
      });
      for (final op in ops) {
        await op.afterCommit?.call(_db);
      }
    } catch (e, s) {
      error = e;
      stack = s;
    }
    _pending.removeRange(0, ops.length);
    if (error == null) {
      for (final op in ops) {
        op.done.complete(true);
      }
      return;
    }
    // Disk kept its old state: make memory match it, then re-apply the
    // writes still queued behind this one.
    try {
      await _load();
      for (final op in _pending) {
        op.memory();
      }
    } catch (reloadError, reloadStack) {
      _report(reloadError, reloadStack, 'while reloading after a failed write');
    }
    _report(error, stack!, 'while writing to SQLite');
    if (!_writeErrors.isClosed) _writeErrors.add(error);
    for (final op in ops) {
      op.done.complete(false);
    }
  }

  static void _report(Object error, StackTrace stack, String context) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'workout_planner storage',
        context: ErrorDescription(context),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Key/value documents

  String? getValue(String key) => _kv[key];

  /// Stores [value] under [key]; null removes the key.
  Future<bool> setValue(String key, String? value) {
    if (value == null) {
      return _write(
        () => _kv.remove(key),
        (txn) => txn.delete('kv', where: 'key = ?', whereArgs: [key]),
      );
    }
    return _write(
      () => _kv[key] = value,
      (txn) => txn.insert('kv', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace),
    );
  }

  // ---------------------------------------------------------------------------
  // Session logs

  /// Each stored log's JSON, in list order.
  List<String> get sessionLogJson => [for (final row in _logs) row.json];

  int get sessionLogCount => _logs.length;

  Future<bool> appendSessionLog(WorkoutSessionLog log) {
    final json = jsonEncode(log.toJson());
    return _write(() => _logs.add(_LogRow(log.id, json)), (txn) async {
      final next =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COALESCE(MAX(position), -1) + 1 FROM session_logs',
            ),
          ) ??
          0;
      final batch = txn.batch();
      _insertLog(batch, next, log, json);
      await batch.commit(noResult: true);
    });
  }

  /// Replaces every stored log with [log]'s id.
  Future<bool> updateSessionLog(WorkoutSessionLog log) {
    final json = jsonEncode(log.toJson());
    return _write(
      () {
        for (final row in _logs) {
          if (row.id == log.id) row.json = json;
        }
      },
      (txn) async {
        final rows = await txn.query(
          'session_logs',
          columns: ['position'],
          where: 'id = ?',
          whereArgs: [log.id],
        );
        final batch = txn.batch();
        for (final row in rows) {
          final position = row['position'] as int;
          batch.delete(
            'session_logs',
            where: 'position = ?',
            whereArgs: [position],
          );
          batch.delete(
            'session_sets',
            where: 'log_position = ?',
            whereArgs: [position],
          );
          _insertLog(batch, position, log, json);
        }
        await batch.commit(noResult: true);
      },
    );
  }

  Future<bool> deleteSessionLog(String id) {
    return _write(() => _logs.removeWhere((row) => row.id == id), (txn) async {
      await txn.delete(
        'session_sets',
        where:
            'log_position IN (SELECT position FROM session_logs '
            'WHERE id = ?)',
        whereArgs: [id],
      );
      await txn.delete('session_logs', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Replaces the whole history (imports and server merges).
  Future<bool> replaceSessionLogs(List<WorkoutSessionLog> logs) {
    final rows = [
      for (final log in logs) _LogRow(log.id, jsonEncode(log.toJson())),
    ];
    return _write(
      () => _logs
        ..clear()
        ..addAll([for (final row in rows) _LogRow(row.id, row.json)]),
      (txn) async {
        await txn.delete('session_sets');
        await txn.delete('session_logs');
        final batch = txn.batch();
        for (var i = 0; i < logs.length; i++) {
          _insertLog(batch, i, logs[i], rows[i].json);
        }
        await batch.commit(noResult: true);
      },
    );
  }

  static void _insertLog(
    Batch batch,
    int position,
    WorkoutSessionLog log,
    String json,
  ) {
    batch.insert('session_logs', {
      'position': position,
      'id': log.id,
      'workout_key': log.workoutKey,
      'start_time': log.startTime.millisecondsSinceEpoch,
      'end_time': log.endTime.millisecondsSinceEpoch,
      'json': json,
    });
    for (final set in log.completedSets) {
      batch.insert('session_sets', {
        'log_position': position,
        'set_id': set.setId,
        'exercise_id': set.exerciseId,
        'exercise_name': set.exerciseName,
        'set_number': set.setNumber,
        'weight': set.weight,
        'reps': set.reps,
        'unit': set.unit.name,
        'completed_at': set.completedAt.millisecondsSinceEpoch,
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Indexed history queries

  /// Sessions that started in [from, to), oldest first.
  Future<List<WorkoutSessionLog>> sessionLogsBetween(
    DateTime from,
    DateTime to,
  ) async {
    await _tail;
    final rows = await _db.query(
      'session_logs',
      columns: ['json'],
      where: 'start_time >= ? AND start_time < ?',
      whereArgs: [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
      orderBy: 'start_time, position',
    );
    return [
      for (final row in rows)
        WorkoutSessionLog.fromJson(
          jsonDecode(row['json'] as String) as Map<String, dynamic>,
        ),
    ];
  }

  /// Every completed set of one exercise, oldest first.
  Future<List<CompletedSetLog>> setsForExercise(String exerciseId) async {
    await _tail;
    final rows = await _db.query(
      'session_sets',
      where: 'exercise_id = ?',
      whereArgs: [exerciseId],
      orderBy: 'completed_at, log_position, set_number',
    );
    return [
      for (final row in rows)
        CompletedSetLog(
          setId: row['set_id'] as String,
          exerciseId: row['exercise_id'] as String,
          exerciseName: row['exercise_name'] as String,
          setNumber: row['set_number'] as int,
          weight: (row['weight'] as num).toDouble(),
          reps: row['reps'] as int,
          unit: WeightUnitExtension.fromString(row['unit'] as String),
          completedAt: DateTime.fromMillisecondsSinceEpoch(
            row['completed_at'] as int,
          ),
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Wipe

  /// Deletes all app data, including old entries kept from the import. The
  /// import marker stays, so data the old store may still hold is never
  /// imported again.
  Future<bool> clearData() {
    return _write(
      () {
        _kv.clear();
        _logs.clear();
      },
      (txn) async {
        await txn.delete('session_sets');
        await txn.delete('session_logs');
        await txn.delete('kv');
        await txn.delete('legacy_skipped');
      },
      afterCommit: (db) async {
        // Cannot run inside the delete transaction; reclaims and rewrites the
        // file so deleted rows are not left in free pages.
        await db.execute('VACUUM');
      },
    );
  }

  // ---------------------------------------------------------------------------
  // One-time import from shared_preferences

  /// True once an import from the old store was verified and marked.
  bool get legacyImported => _legacyImported;

  /// Copies the old store's data in one transaction, reads it back to check
  /// counts and content, then marks the import done. Safe to call again after
  /// a failure or a kill at any point: it always starts over, replacing what
  /// an earlier attempt wrote. Call it only while the old store is the source
  /// of truth (the caller decides; see `LocalStorageService.open`).
  ///
  /// [values] are the documents for `kv` (null = absent). [sessionLogs] are
  /// the old raw JSON strings; entries that do not parse are skipped (the old
  /// store never showed them either), counted in the marker and kept verbatim
  /// in `legacy_skipped`.
  Future<void> importLegacy({
    required Map<String, String?> values,
    required List<String> sessionLogs,
    @visibleForTesting void Function(LegacyImportStep step)? onStep,
  }) async {
    await _tail;

    final logs = <(String, WorkoutSessionLog)>[];
    final skipped = <String>[];
    for (final raw in sessionLogs) {
      try {
        final log = WorkoutSessionLog.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        logs.add((raw, log));
      } catch (_) {
        skipped.add(raw);
      }
    }
    final present = <String, String>{
      for (final e in values.entries)
        if (e.value != null) e.key: e.value!,
    };
    final expectedSets = logs.fold<int>(
      0,
      (sum, e) => sum + e.$2.completedSets.length,
    );

    await _db.transaction((txn) async {
      // Start over: an earlier attempt may have committed without a marker.
      await txn.delete('session_sets');
      await txn.delete('session_logs');
      await txn.delete('kv');
      await txn.delete('legacy_skipped');
      await txn.delete('meta', where: 'key = ?', whereArgs: [metaLegacyImport]);
      final batch = txn.batch();
      for (var i = 0; i < logs.length; i++) {
        _insertLog(batch, i, logs[i].$2, logs[i].$1);
      }
      for (final raw in skipped) {
        batch.insert('legacy_skipped', {
          'key': 'workout_session_logs',
          'raw': raw,
        });
      }
      present.forEach((key, value) {
        batch.insert('kv', {'key': key, 'value': value});
      });
      await batch.commit(noResult: true);
      onStep?.call(LegacyImportStep.rowsWritten);
    });
    onStep?.call(LegacyImportStep.committed);

    await _verifyImport(logs.map((e) => e.$1).toList(), present, expectedSets);
    onStep?.call(LegacyImportStep.verified);

    await _db.insert('meta', {
      'key': metaLegacyImport,
      'value': jsonEncode({
        'at': _now().toIso8601String(),
        'sessions': logs.length,
        'skippedSessions': skipped.length,
        'keys': present.keys.toList()..sort(),
      }),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _load();
  }

  Future<void> _verifyImport(
    List<String> expectedLogs,
    Map<String, String> expectedValues,
    int expectedSets,
  ) async {
    final rows = await _db.query(
      'session_logs',
      columns: ['position', 'json'],
      orderBy: 'position',
    );
    if (rows.length != expectedLogs.length) {
      throw LegacyImportException(
        'session count ${rows.length}, expected ${expectedLogs.length}',
      );
    }
    for (var i = 0; i < rows.length; i++) {
      if (rows[i]['position'] != i || rows[i]['json'] != expectedLogs[i]) {
        throw LegacyImportException('session $i does not match');
      }
    }
    final sets =
        Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM session_sets'),
        ) ??
        -1;
    if (sets != expectedSets) {
      throw LegacyImportException('set count $sets, expected $expectedSets');
    }
    final kvRows = await _db.query('kv');
    if (kvRows.length != expectedValues.length) {
      throw LegacyImportException(
        'document count ${kvRows.length}, expected ${expectedValues.length}',
      );
    }
    for (final row in kvRows) {
      if (expectedValues[row['key']] != row['value']) {
        throw LegacyImportException('document ${row['key']} does not match');
      }
    }
  }
}

class _LogRow {
  final String id;
  String json;

  _LogRow(this.id, this.json);
}

/// One queued write: its effect on the in-memory copy and its transaction
/// step.
class _Op {
  final void Function() memory;
  final Future<void> Function(Transaction txn) disk;
  final Future<void> Function(Database db)? afterCommit;
  final Completer<bool> done = Completer<bool>();

  _Op(this.memory, this.disk, this.afterCommit);
}
