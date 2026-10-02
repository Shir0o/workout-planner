import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/models.dart';

class LocalStorageService {
  static const String keyUnit = 'unit';
  static const String keyLoggerView = 'wp-logger-view';
  static const String keyCoachingTips = 'coaching_tips_enabled';
  static const String keyProgressionReminder = 'progression_reminder_weeks';
  static const String keyActivePlan = 'active_plan';
  static const String keySessionLogs = 'workout_session_logs';
  static const String keyOnboardingComplete = 'onboarding_complete';

  final SharedPreferences _prefs;

  LocalStorageService(this._prefs);

  static Future<LocalStorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalStorageService(prefs);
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
    final raw = _prefs.getString(keyActivePlan);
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
    return _prefs.setString(keyActivePlan, raw);
  }

  // Workout Session Logs
  List<WorkoutSessionLog> getWorkoutSessionLogs() {
    final rawList = _prefs.getStringList(keySessionLogs);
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

  Future<bool> saveWorkoutSessionLog(WorkoutSessionLog log) async {
    final logs = getWorkoutSessionLogs();
    logs.add(log);
    final rawList = logs.map((l) => jsonEncode(l.toJson())).toList();
    return _prefs.setStringList(keySessionLogs, rawList);
  }

  Future<bool> clearAll() async {
    return _prefs.clear();
  }
}
