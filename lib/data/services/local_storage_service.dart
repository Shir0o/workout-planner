import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show DatabaseFactory;

import '../../domain/models/models.dart';
import 'sqlite_store.dart';

/// App storage. Small settings live in shared_preferences. Session history,
/// plans, the active session, plan changes and the sync outbox live in SQLite
/// ([SqliteStore]) on Android and iOS; on web, and when built without a
/// [SqliteStore], everything stays in shared_preferences as before.
class LocalStorageService {
  static const String keyUnit = 'unit';
  static const String keyLoggerView = 'wp-logger-view';
  static const String keyCoachingTips = 'coaching_tips_enabled';
  static const String keyProgressionReminder = 'progression_reminder_weeks';
  static const String keyActivePlan = 'active_plan';
  static const String keyActiveSession = 'active_session';
  static const String keyPlanStartedAt = 'plan_started_at';
  static const String keySessionLogs = 'workout_session_logs';
  static const String keyOnboardingComplete = 'onboarding_complete';

  /// Set once the old shared_preferences data was copied to SQLite and
  /// verified. From then on SQLite holds the newest data, so a SQLite failure
  /// must not fall back to the older copy.
  static const String keySqliteMigrated = 'storage_sqlite_migrated_v1';

  /// Keys whose documents move to SQLite. The old values are copied once for
  /// pre-SQLite installs, then removed from shared_preferences once SQLite
  /// holds the data.
  static const List<String> sqliteKeys = [
    keyActivePlan,
    keyOtherPlans,
    keyActiveSession,
    keyPlanChanges,
    keyPendingPlanChangeId,
    keyOutbox,
    keySessionTombstones,
  ];

  /// Of [sqliteKeys], the ones shared_preferences stored as a string list.
  static const Set<String> _stringListKeys = {
    keyOtherPlans,
    keyPlanChanges,
    keyOutbox,
    keySessionTombstones,
  };

  final SharedPreferences _prefs;
  final SqliteStore? _sql;

  /// True when SQLite's database was missing after the migration and the
  /// older shared_preferences copy was imported instead.
  final bool restoredFromLegacyCopy;

  LocalStorageService(
    this._prefs, {
    SqliteStore? sqlite,
    this.restoredFromLegacyCopy = false,
  }) : _sql = sqlite;

  /// SQLite store behind this service, if any.
  SqliteStore? get sqlite => _sql;

  /// True when history and plans are stored in SQLite.
  bool get usesSqlite => _sql != null;

  /// Writes that failed. Memory is already back in line with disk; the app
  /// should tell the user the change was not saved.
  Stream<Object> get writeErrors => _sql?.writeErrors ?? const Stream.empty();

  /// Completes once every queued write has reached the database.
  Future<void> flush() async => _sql?.flush();

  /// Runs [body], committing the SQLite writes it issues (synchronously) as
  /// one transaction. On shared_preferences it just runs [body].
  void atomically(void Function() body) {
    final sql = _sql;
    if (sql == null) return body();
    sql.atomically(body);
  }

  /// Opens storage for the app: SQLite where available (migrating the old
  /// shared_preferences data once), shared_preferences only on web.
  static Future<LocalStorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    if (kIsWeb) return LocalStorageService(prefs);
    return open(prefs);
  }

  /// Opens the SQLite store and imports the old data when it is still the
  /// source of truth.
  ///
  /// [keySqliteMigrated] in shared_preferences records which store is the
  /// source of truth. It is set only after the import is verified and marked
  /// in SQLite, and the app writes to SQLite only while it is set. So:
  /// - flag unset: shared_preferences holds the newest data (a first launch,
  ///   a kill before the flag was written, or launches that fell back to
  ///   shared_preferences). Import it again, replacing SQLite's copy — unless
  ///   SQLite already holds a verified import and there is no legacy copy left
  ///   to import, in which case SQLite's data stays and only the flag is set.
  /// - flag set and SQLite marked: SQLite holds the newest data.
  /// - flag set but SQLite unmarked: the database was lost. This is reported,
  ///   then any old shared_preferences copy is imported as the best data left
  ///   ([restoredFromLegacyCopy]).
  ///
  /// If SQLite cannot be opened or the import does not verify while the
  /// flag is unset, the app keeps running on shared_preferences and retries
  /// next launch. With the flag set, the error is rethrown rather than showing
  /// the older copy.
  static Future<LocalStorageService> open(
    SharedPreferences prefs, {
    DatabaseFactory? databaseFactory,
    String path = SqliteStore.fileName,
    DateTime Function()? now,
    @visibleForTesting
    Future<bool> Function(SharedPreferences prefs)? writeMigratedFlag,
  }) async {
    final migrated = prefs.getBool(keySqliteMigrated) ?? false;
    SqliteStore? store;
    var restored = false;
    try {
      store = await SqliteStore.open(
        factory: databaseFactory,
        path: path,
        now: now,
      );
      final legacyLogs = prefs.getStringList(keySessionLogs) ?? const [];
      final legacyValues = legacyDocuments(prefs);
      final hasLegacyCopy =
          legacyValues.values.any((value) => value != null) ||
          legacyLogs.isNotEmpty;
      if (migrated && !store.legacyImported) {
        restored = hasLegacyCopy;
        _report(
          StateError('SQLite database missing after migration'),
          StackTrace.current,
          hasLegacyCopy
              ? 'restoring from the older shared_preferences copy'
              : 'starting with an empty SQLite database',
        );
      }
      if (!store.legacyImported || (!migrated && hasLegacyCopy)) {
        await store.importLegacy(values: legacyValues, sessionLogs: legacyLogs);
      }
    } catch (error, stack) {
      _report(error, stack, 'while opening SQLite storage');
      if (migrated) rethrow;
      await _closeQuietly(store);
      return LocalStorageService(prefs);
    }
    if (!migrated) {
      var flagged = false;
      try {
        flagged = await (writeMigratedFlag != null
            ? writeMigratedFlag(prefs)
            : prefs.setBool(keySqliteMigrated, true));
      } catch (error, stack) {
        _report(error, stack, 'while marking the SQLite migration');
      }
      if (!flagged) {
        // SQLite must not take writes the next launch would not trust.
        await _closeQuietly(store);
        return LocalStorageService(prefs);
      }
    }
    await _removeLegacyCopy(prefs);
    return LocalStorageService(
      prefs,
      sqlite: store,
      restoredFromLegacyCopy: restored,
    );
  }

  /// Removes the migrated documents and session logs from shared_preferences.
  /// Small settings and [keySqliteMigrated] stay. Called only after SQLite
  /// holds the data (or is a validated store from a previous launch).
  static Future<void> _removeLegacyCopy(SharedPreferences prefs) async {
    for (final key in [keySessionLogs, ...sqliteKeys]) {
      try {
        await prefs.remove(key);
      } catch (error, stack) {
        _report(error, stack, 'while removing the legacy $key copy');
      }
    }
  }

  static Future<void> _closeQuietly(SqliteStore? store) async {
    try {
      await store?.close();
    } catch (_) {}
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

  /// The old store's documents for [sqliteKeys], as SQLite stores them.
  @visibleForTesting
  static Map<String, String?> legacyDocuments(SharedPreferences prefs) => {
    for (final key in sqliteKeys) key: _legacyValue(prefs, key),
  };

  /// A legacy document as SQLite stores it: string lists become JSON arrays.
  static String? _legacyValue(SharedPreferences prefs, String key) {
    if (_stringListKeys.contains(key)) {
      final list = prefs.getStringList(key);
      return list == null ? null : jsonEncode(list);
    }
    return prefs.getString(key);
  }

  String? _getString(String key) {
    final sql = _sql;
    if (sql != null && sqliteKeys.contains(key)) return sql.getValue(key);
    return _prefs.getString(key);
  }

  Future<bool> _setString(String key, String value) {
    final sql = _sql;
    if (sql != null && sqliteKeys.contains(key)) {
      return sql.setValue(key, value);
    }
    return _prefs.setString(key, value);
  }

  List<String>? _getStringList(String key) {
    final sql = _sql;
    if (sql != null && sqliteKeys.contains(key)) {
      final raw = sql.getValue(key);
      if (raw == null) return null;
      try {
        return (jsonDecode(raw) as List<dynamic>).cast<String>().toList();
      } catch (_) {
        return null;
      }
    }
    return _prefs.getStringList(key);
  }

  Future<bool> _setStringList(String key, List<String> value) {
    final sql = _sql;
    if (sql != null && sqliteKeys.contains(key)) {
      return sql.setValue(key, jsonEncode(value));
    }
    return _prefs.setStringList(key, value);
  }

  Future<bool> _remove(String key) {
    final sql = _sql;
    if (sql != null && sqliteKeys.contains(key)) return sql.setValue(key, null);
    return _prefs.remove(key);
  }

  // Onboarding Complete: bool, default false
  bool isOnboardingComplete() {
    return _prefs.getBool(keyOnboardingComplete) ?? false;
  }

  Future<bool> setOnboardingComplete(bool complete) async {
    return _prefs.setBool(keyOnboardingComplete, complete);
  }

  // Preferred Unit: 'kg' or 'lb', default 'kg'
  WeightUnit getUnit() {
    final raw = _prefs.getString(keyUnit);
    if (raw == null) return WeightUnit.kg;
    return WeightUnitExtension.fromString(raw);
  }

  Future<bool> setUnit(WeightUnit unit) async {
    return _prefs.setString(keyUnit, unit.name);
  }

  // Preferred Logger View: 'list', 'chips', 'focus', default 'focus' (key: 'wp-logger-view')
  String getLoggerView() {
    return _prefs.getString(keyLoggerView) ?? 'focus';
  }

  Future<bool> setLoggerView(String view) async {
    return _prefs.setString(keyLoggerView, view);
  }

  // Coaching tips enabled: bool, default true
  bool getCoachingTipsEnabled() {
    return _prefs.getBool(keyCoachingTips) ?? true;
  }

  Future<bool> setCoachingTipsEnabled(bool enabled) async {
    return _prefs.setBool(keyCoachingTips, enabled);
  }

  // Progression reminder weeks: int, default 2
  int getProgressionReminderWeeks() {
    return _prefs.getInt(keyProgressionReminder) ?? 2;
  }

  Future<bool> setProgressionReminderWeeks(int weeks) async {
    return _prefs.setInt(keyProgressionReminder, weeks);
  }

  // Active Plan: JSON string representation
  Plan? getActivePlan() {
    final raw = _getString(keyActivePlan);
    if (raw == null || raw.isEmpty) return null;
    try {
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      return Plan.fromJson(jsonMap);
    } catch (_) {
      return null;
    }
  }

  Future<bool> setActivePlan(Plan plan) async {
    final raw = jsonEncode(plan.toJson());
    return _setString(keyActivePlan, raw);
  }

  DateTime? getPlanStartedAt() {
    final raw = _prefs.getString(keyPlanStartedAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<bool> setPlanStartedAt(DateTime date) {
    return _prefs.setString(keyPlanStartedAt, date.toIso8601String());
  }

  static const String keyOtherPlans = 'other_plans';

  /// Plans set aside when a new plan starts or another plan is activated.
  List<Plan> getOtherPlans() {
    final rawList = _getStringList(keyOtherPlans);
    if (rawList == null) return [];
    final plans = <Plan>[];
    for (final raw in rawList) {
      try {
        plans.add(Plan.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {
        // Skip malformed plan entry
      }
    }
    return plans;
  }

  Future<bool> setOtherPlans(List<Plan> plans) async {
    final rawList = plans.map((p) => jsonEncode(p.toJson())).toList();
    return _setStringList(keyOtherPlans, rawList);
  }

  // Active session: JSON string, cleared when the workout finishes or is discarded.
  ActiveSession? getActiveSession() {
    final raw = _getString(keyActiveSession);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ActiveSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<bool> setActiveSession(ActiveSession session) async {
    return _setString(keyActiveSession, jsonEncode(session.toJson()));
  }

  Future<bool> clearActiveSession() {
    return _remove(keyActiveSession);
  }

  // Workout Session Logs
  List<WorkoutSessionLog> getWorkoutSessionLogs() {
    final rawList =
        _sql?.sessionLogJson ?? _prefs.getStringList(keySessionLogs);
    if (rawList == null) return [];
    final logs = <WorkoutSessionLog>[];
    for (final raw in rawList) {
      try {
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        logs.add(WorkoutSessionLog.fromJson(jsonMap));
      } catch (_) {
        // Skip malformed log entry
      }
    }
    return logs;
  }

  /// Appends one log. On SQLite this writes only the new rows.
  Future<bool> saveWorkoutSessionLog(WorkoutSessionLog log) async {
    final sql = _sql;
    if (sql != null) return sql.appendSessionLog(log);
    final logs = getWorkoutSessionLogs();
    logs.add(log);
    final rawList = logs.map((l) => jsonEncode(l.toJson())).toList();
    return _prefs.setStringList(keySessionLogs, rawList);
  }

  Future<bool> setWorkoutSessionLogs(List<WorkoutSessionLog> logs) async {
    final sql = _sql;
    if (sql != null) return sql.replaceSessionLogs(logs);
    final rawList = logs.map((l) => jsonEncode(l.toJson())).toList();
    return _prefs.setStringList(keySessionLogs, rawList);
  }

  /// Replaces the stored log with the same id (e.g. after editing a past day).
  Future<bool> updateWorkoutSessionLog(WorkoutSessionLog log) async {
    final sql = _sql;
    if (sql != null) return sql.updateSessionLog(log);
    final logs = getWorkoutSessionLogs()
        .map((l) => l.id == log.id ? log : l)
        .toList();
    final rawList = logs.map((l) => jsonEncode(l.toJson())).toList();
    return _prefs.setStringList(keySessionLogs, rawList);
  }

  Future<bool> deleteWorkoutSessionLog(String id) async {
    final sql = _sql;
    if (sql != null) return sql.deleteSessionLog(id);
    final logs = getWorkoutSessionLogs()..removeWhere((l) => l.id == id);
    final rawList = logs.map((l) => jsonEncode(l.toJson())).toList();
    return _prefs.setStringList(keySessionLogs, rawList);
  }

  /// Sessions that started in [from, to), oldest first (indexed on SQLite).
  Future<List<WorkoutSessionLog>> getWorkoutSessionLogsBetween(
    DateTime from,
    DateTime to,
  ) async {
    final sql = _sql;
    if (sql != null) return sql.sessionLogsBetween(from, to);
    return getWorkoutSessionLogs()
        .where((l) => !l.startTime.isBefore(from) && l.startTime.isBefore(to))
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  /// Every completed set of one exercise, oldest first (indexed on SQLite).
  Future<List<CompletedSetLog>> getCompletedSetsForExercise(
    String exerciseId,
  ) async {
    final sql = _sql;
    if (sql != null) return sql.setsForExercise(exerciseId);
    return [
      for (final log in getWorkoutSessionLogs())
        ...log.completedSets.where((s) => s.exerciseId == exerciseId),
    ]..sort((a, b) => a.completedAt.compareTo(b.completedAt));
  }

  /// Sessions deleted on this device. A pull must not bring them back, and the
  /// id stays here until the server confirms the delete.
  List<String> getSessionTombstones() =>
      _getStringList(keySessionTombstones) ?? const [];

  Future<bool> addSessionTombstone(String id) async {
    final ids = List<String>.from(getSessionTombstones())..remove(id);
    ids.add(id);
    final capped = ids.length > 500 ? ids.sublist(ids.length - 500) : ids;
    return _setStringList(keySessionTombstones, capped);
  }

  Future<bool> removeSessionTombstone(String id) async {
    final ids = List<String>.from(getSessionTombstones())..remove(id);
    return _setStringList(keySessionTombstones, ids);
  }

  static const String keyPlanChanges = 'plan_changes';
  static const String keyPendingPlanChangeId = 'pending_plan_change_id';

  /// How many recent [PlanChange]s are kept (oldest are dropped first).
  static const int maxPlanChanges = 20;

  // Recent plan changes (AI change card + Undo), oldest first
  List<PlanChange> getPlanChanges() {
    final rawList = _getStringList(keyPlanChanges);
    if (rawList == null) return [];
    final changes = <PlanChange>[];
    for (final raw in rawList) {
      try {
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        changes.add(PlanChange.fromJson(jsonMap));
      } catch (_) {
        // Skip malformed
      }
    }
    return changes;
  }

  Future<bool> setPlanChanges(List<PlanChange> changes) async {
    final kept = changes.length > maxPlanChanges
        ? changes.sublist(changes.length - maxPlanChanges)
        : changes;
    final rawList = kept.map((c) => jsonEncode(c.toJson())).toList();
    return _setStringList(keyPlanChanges, rawList);
  }

  // Id of a remote change held until the active workout finishes (§5.5)
  String? getPendingPlanChangeId() {
    return _getString(keyPendingPlanChangeId);
  }

  Future<bool> setPendingPlanChangeId(String? id) async {
    if (id == null) {
      return _remove(keyPendingPlanChangeId);
    }
    return _setString(keyPendingPlanChangeId, id);
  }

  static const String keyConnectedAis = 'connected_ais';
  static const String keyUserEmail = 'user_email';
  static const String keyHasAccount = 'has_account';

  // User Account Email & Status
  String? getUserEmail() {
    return _prefs.getString(keyUserEmail);
  }

  Future<bool> setUserEmail(String? email) async {
    if (email == null) {
      return _prefs.remove(keyUserEmail);
    }
    return _prefs.setString(keyUserEmail, email);
  }

  bool hasAccount() {
    return _prefs.getBool(keyHasAccount) ?? false;
  }

  Future<bool> setHasAccount(bool hasAccount) async {
    return _prefs.setBool(keyHasAccount, hasAccount);
  }

  // Connected AIs
  List<ConnectedAi>? getConnectedAis() {
    final rawList = _prefs.getStringList(keyConnectedAis);
    if (rawList == null) return null;
    final ais = <ConnectedAi>[];
    for (final raw in rawList) {
      try {
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        ais.add(ConnectedAi.fromJson(jsonMap));
      } catch (_) {
        // Skip malformed
      }
    }
    return ais;
  }

  Future<bool> setConnectedAis(List<ConnectedAi> ais) async {
    final rawList = ais.map((a) => jsonEncode(a.toJson())).toList();
    return _prefs.setStringList(keyConnectedAis, rawList);
  }

  static const String keyUserId = 'sync_user_id';
  static const String keyPlanVersion = 'sync_plan_version';
  static const String keyOutbox = 'sync_outbox';

  // Sync state (docs/spec/MVP.md §5.2); the device secret is in secure storage
  String? getUserId() {
    return _prefs.getString(keyUserId);
  }

  Future<bool> setUserId(String? userId) async {
    if (userId == null) {
      return _prefs.remove(keyUserId);
    }
    return _prefs.setString(keyUserId, userId);
  }

  /// Server plan version the local plan is based on; 0 before the first sync.
  int getPlanVersion() {
    return _prefs.getInt(keyPlanVersion) ?? 0;
  }

  Future<bool> setPlanVersion(int version) async {
    return _prefs.setInt(keyPlanVersion, version);
  }

  /// Pending sync operations, oldest first.
  List<Map<String, dynamic>> getOutbox() {
    final rawList = _getStringList(keyOutbox);
    if (rawList == null) return [];
    final ops = <Map<String, dynamic>>[];
    for (final raw in rawList) {
      try {
        ops.add(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // Skip malformed
      }
    }
    return ops;
  }

  Future<bool> setOutbox(List<Map<String, dynamic>> ops) async {
    if (ops.isEmpty) {
      return _remove(keyOutbox);
    }
    return _setStringList(keyOutbox, ops.map(jsonEncode).toList());
  }

  static const String keyNotificationPrefs = 'notification_preferences';
  static const String keyDismissedTips = 'dismissed_tips';

  // Turn 11: Notification Preferences
  NotificationPreferences getNotificationPreferences() {
    final raw = _prefs.getString(keyNotificationPrefs);
    if (raw == null || raw.isEmpty) return const NotificationPreferences();
    try {
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      return NotificationPreferences.fromJson(jsonMap);
    } catch (_) {
      return const NotificationPreferences();
    }
  }

  Future<bool> setNotificationPreferences(NotificationPreferences prefs) async {
    final raw = jsonEncode(prefs.toJson());
    return _prefs.setString(keyNotificationPrefs, raw);
  }

  // Turn 10: Dismissed Tips (show once per situation)
  List<String> getDismissedTips() {
    return _prefs.getStringList(keyDismissedTips) ?? [];
  }

  Future<bool> setTipDismissed(String tipKey) async {
    final list = getDismissedTips().toList();
    if (!list.contains(tipKey)) {
      list.add(tipKey);
      return _prefs.setStringList(keyDismissedTips, list);
    }
    return true;
  }

  static const String keySubscriptionInfo = 'subscription_info';
  static const String keyCoachClients = 'coach_clients';
  static const String keyClientCoachRelationship = 'client_coach_relationship';
  static const String keyHeldAiEdit = 'held_ai_edit';
  static const String keySessionTombstones = 'session_tombstones';

  // Turn 7: Subscription Info
  SubscriptionInfo getSubscriptionInfo() {
    final raw = _prefs.getString(keySubscriptionInfo);
    if (raw == null || raw.isEmpty) return const SubscriptionInfo();
    try {
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      return SubscriptionInfo.fromJson(jsonMap);
    } catch (_) {
      return const SubscriptionInfo();
    }
  }

  Future<bool> setSubscriptionInfo(SubscriptionInfo info) async {
    final raw = jsonEncode(info.toJson());
    return _prefs.setString(keySubscriptionInfo, raw);
  }

  // Turn 7i: Held AI Edit
  HeldAiEdit? getHeldAiEdit() {
    final raw = _prefs.getString(keyHeldAiEdit);
    if (raw == null || raw.isEmpty) return null;
    try {
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      return HeldAiEdit.fromJson(jsonMap);
    } catch (_) {
      return null;
    }
  }

  Future<bool> setHeldAiEdit(HeldAiEdit? edit) async {
    if (edit == null) {
      return _prefs.remove(keyHeldAiEdit);
    }
    final raw = jsonEncode(edit.toJson());
    return _prefs.setString(keyHeldAiEdit, raw);
  }

  // Turn 8: Coach Clients
  List<CoachClient>? getCoachClients() {
    final rawList = _prefs.getStringList(keyCoachClients);
    if (rawList == null) return null;
    final clients = <CoachClient>[];
    for (final raw in rawList) {
      try {
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        clients.add(CoachClient.fromJson(jsonMap));
      } catch (_) {
        // Skip malformed
      }
    }
    return clients;
  }

  Future<bool> setCoachClients(List<CoachClient> clients) async {
    final rawList = clients.map((c) => jsonEncode(c.toJson())).toList();
    return _prefs.setStringList(keyCoachClients, rawList);
  }

  // Turn 8f/8g: Client Coach Relationship
  ClientCoachRelationship getClientCoachRelationship() {
    final raw = _prefs.getString(keyClientCoachRelationship);
    if (raw == null || raw.isEmpty) return const ClientCoachRelationship();
    try {
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      return ClientCoachRelationship.fromJson(jsonMap);
    } catch (_) {
      return const ClientCoachRelationship();
    }
  }

  Future<bool> setClientCoachRelationship(ClientCoachRelationship rel) async {
    final raw = jsonEncode(rel.toJson());
    return _prefs.setString(keyClientCoachRelationship, raw);
  }

  /// Removes all local data, in SQLite and shared_preferences (including the
  /// old pre-SQLite copy). On SQLite, [keySqliteMigrated] is kept: SQLite
  /// stays the source of truth, so the old copy is never imported again.
  Future<bool> clearAll() async {
    final sql = _sql;
    if (sql == null) return _prefs.clear();
    var ok = await sql.clearData();
    for (final key in _prefs.getKeys().toList()) {
      if (key == keySqliteMigrated) continue;
      ok = await _prefs.remove(key) && ok;
    }
    return await _prefs.setBool(keySqliteMigrated, true) && ok;
  }

  Future<bool> wipeData() => clearAll();
}
