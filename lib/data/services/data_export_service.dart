import 'dart:convert';

import 'package:intl/intl.dart';

import '../../domain/models/models.dart';

class DataExportService {
  DataExportService._();

  /// Generates pretty-printed JSON containing plans, workout logs, PRs/progress, and settings
  static String generateJson({
    required Plan? activePlan,
    required List<Plan> otherPlans,
    required List<PastSession> pastSessions,
    required List<WorkoutSessionLog> sessionLogs,
    required WeightUnit preferredUnit,
    required String loggerView,
    required int progressionReminderWeeks,
    required bool coachingTipsEnabled,
    String? userEmail,
  }) {
    final allPlans = <Map<String, dynamic>>[];
    if (activePlan != null) {
      allPlans.add({'status': 'active', ...activePlan.toJson()});
    }
    for (final plan in otherPlans) {
      allPlans.add({'status': 'saved', ...plan.toJson()});
    }

    final allSessions = pastSessions
        .map(
          (s) => {
            'id': s.id,
            'date': s.date.toIso8601String(),
            'workoutKey': s.workoutKey,
            'workoutTitle': s.workoutTitle,
            'durationMinutes': s.durationMinutes,
            'timeRange': s.timeRange,
            'totalSets': s.totalSets,
            'totalVolumeKg': s.totalVolumeKg,
            'prCount': s.prCount,
            'exercises': s.exercises
                .map(
                  (e) => {
                    'id': e.id,
                    'name': e.name,
                    'prBadge': e.prBadge,
                    'sets': e.sets
                        .map(
                          (set) => {
                            'id': set.id,
                            'weight': set.weight,
                            'reps': set.reps,
                            'customRepsLabel': set.customRepsLabel,
                            'display': set.displayString,
                          },
                        )
                        .toList(),
                  },
                )
                .toList(),
          },
        )
        .toList();

    final logs = sessionLogs.map((l) => l.toJson()).toList();

    final exportData = {
      'app': 'Workout Planner',
      'version': '1.0.0',
      'exportedAt': DateTime.now().toIso8601String(),
      'account': {'userEmail': userEmail ?? 'alex@hey.com'},
      'settings': {
        'preferredUnit': preferredUnit.label,
        'loggerView': loggerView,
        'progressionReminderWeeks': progressionReminderWeeks,
        'coachingTipsEnabled': coachingTipsEnabled,
      },
      'plans': allPlans,
      'pastSessions': allSessions,
      'sessionLogs': logs,
    };

    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(exportData);
  }

  /// Generates CSV format with one row per set
  /// Headers: date,workout,exercise,set,weight,reps,rir,e1rm
  static String generateCsv({
    required List<PastSession> pastSessions,
    required List<WorkoutSessionLog> sessionLogs,
    WeightUnit unit = WeightUnit.kg,
  }) {
    final buffer = StringBuffer();
    // Header row
    buffer.writeln('date,workout,exercise,set,weight,reps,rir,e1rm');

    final dateFormat = DateFormat('yyyy-MM-dd');

    // 1. Process pastSessions
    for (final session in pastSessions) {
      final dateStr = dateFormat.format(session.date);
      final workoutTitle = _escapeCsv(session.workoutTitle);

      for (final ex in session.exercises) {
        final exName = _escapeCsv(ex.name);

        for (int i = 0; i < ex.sets.length; i++) {
          final s = ex.sets[i];
          final setNum = i + 1;
          final weight = s.weight;
          final reps = s.reps;
          const rir = 2; // Default hypertrophy target is ~2 RIR per Galpin spec
          final e1rm = DomainCalculations.calculateE1RM(
            weight: weight,
            reps: reps,
          ).toStringAsFixed(1);

          buffer.writeln(
            '$dateStr,$workoutTitle,$exName,$setNum,$weight,$reps,$rir,$e1rm',
          );
        }
      }
    }

    // 2. Process real-time sessionLogs
    for (final log in sessionLogs) {
      final dateStr = dateFormat.format(log.startTime);
      final workoutTitle = _escapeCsv(log.workoutTitle);

      for (final s in log.completedSets) {
        final exName = _escapeCsv(s.exerciseName);
        final setNum = s.setNumber;
        final weight = s.weight;
        final reps = s.reps;
        const rir = 2;
        final e1rm = DomainCalculations.calculateE1RM(
          weight: weight,
          reps: reps,
        ).toStringAsFixed(1);

        buffer.writeln(
          '$dateStr,$workoutTitle,$exName,$setNum,$weight,$reps,$rir,$e1rm',
        );
      }
    }

    return buffer.toString();
  }

  static String _escapeCsv(String val) {
    if (val.contains(',') || val.contains('"') || val.contains('\n')) {
      return '"${val.replaceAll('"', '""')}"';
    }
    return val;
  }
}
