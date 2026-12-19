enum ExerciseRole { str, hyp, rot, wu }

extension ExerciseRoleExtension on ExerciseRole {
  String get label {
    switch (this) {
      case ExerciseRole.str:
        return 'STR';
      case ExerciseRole.hyp:
        return 'HYP';
      case ExerciseRole.rot:
        return 'ROT';
      case ExerciseRole.wu:
        return 'WU';
    }
  }

  static ExerciseRole fromString(String val) {
    return ExerciseRole.values.firstWhere(
      (e) => e.name == val || e.name.toLowerCase() == val.toLowerCase(),
      orElse: () => ExerciseRole.str,
    );
  }
}

enum WeightUnit { kg, lb }

extension WeightUnitExtension on WeightUnit {
  String get label {
    switch (this) {
      case WeightUnit.kg:
        return 'kg';
      case WeightUnit.lb:
        return 'lb';
    }
  }

  static WeightUnit fromString(String val) {
    return WeightUnit.values.firstWhere(
      (e) => e.name == val || e.name.toLowerCase() == val.toLowerCase(),
      orElse: () => WeightUnit.kg,
    );
  }

  double toKg(double value) {
    if (this == WeightUnit.kg) return value;
    return value / 2.20462;
  }

  double toLb(double value) {
    if (this == WeightUnit.lb) return value;
    return value * 2.20462;
  }
}

/// Input for adding or editing an exercise. Weights are always kg.
class ExerciseDraft {
  final String name;
  final ExerciseRole role;
  final int sets;
  final int reps;
  final double weightKg;
  final int restSeconds;

  const ExerciseDraft({
    required this.name,
    required this.role,
    required this.sets,
    required this.reps,
    required this.weightKg,
    required this.restSeconds,
  });
}

class WorkoutSet {
  final String id;
  final int setNumber;
  final double targetWeight;
  final int targetReps;
  final WeightUnit unit;
  final bool isCompleted;
  final double? actualWeight;
  final int? actualReps;

  const WorkoutSet({
    required this.id,
    required this.setNumber,
    required this.targetWeight,
    required this.targetReps,
    this.unit = WeightUnit.kg,
    this.isCompleted = false,
    this.actualWeight,
    this.actualReps,
  });

  double get loggedWeight => actualWeight ?? targetWeight;
  int get loggedReps => actualReps ?? targetReps;

  WorkoutSet copyWith({
    String? id,
    int? setNumber,
    double? targetWeight,
    int? targetReps,
    WeightUnit? unit,
    bool? isCompleted,
    double? actualWeight,
    int? actualReps,
  }) {
    return WorkoutSet(
      id: id ?? this.id,
      setNumber: setNumber ?? this.setNumber,
      targetWeight: targetWeight ?? this.targetWeight,
      targetReps: targetReps ?? this.targetReps,
      unit: unit ?? this.unit,
      isCompleted: isCompleted ?? this.isCompleted,
      actualWeight: actualWeight ?? this.actualWeight,
      actualReps: actualReps ?? this.actualReps,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'setNumber': setNumber,
      'targetWeight': targetWeight,
      'targetReps': targetReps,
      'unit': unit.name,
      'isCompleted': isCompleted,
      'actualWeight': actualWeight,
      'actualReps': actualReps,
    };
  }

  factory WorkoutSet.fromJson(Map<String, dynamic> json) {
    return WorkoutSet(
      id: json['id'] as String,
      setNumber: json['setNumber'] as int,
      targetWeight: (json['targetWeight'] as num).toDouble(),
      targetReps: json['targetReps'] as int,
      unit: WeightUnitExtension.fromString(json['unit'] as String? ?? 'kg'),
      isCompleted: json['isCompleted'] as bool? ?? false,
      actualWeight: (json['actualWeight'] as num?)?.toDouble(),
      actualReps: json['actualReps'] as int?,
    );
  }
}

class Exercise {
  final String id;
  final String name;
  final ExerciseRole role;
  final String meta; // e.g. "4×4 · 120" or "3×10 · 60"
  final int restTargetSeconds; // e.g. 180 (3 min) or 120
  final List<WorkoutSet> sets;
  final bool changedByAi;
  final String? aiChangeDescription;
  final String? lastSessionMeta; // e.g. "last: 80×6"
  final int weeksInPlan; // e.g. 2
  final bool canProgress; // e.g. true for "TIME TO PROGRESS"
  final List<String> variations; // e.g. ["Close grip", "Paused reps", ...]

  const Exercise({
    required this.id,
    required this.name,
    required this.role,
    required this.meta,
    this.restTargetSeconds = 180,
    required this.sets,
    this.changedByAi = false,
    this.aiChangeDescription,
    this.lastSessionMeta,
    this.weeksInPlan = 2,
    this.canProgress = false,
    this.variations = const [],
  });

  Exercise copyWith({
    String? id,
    String? name,
    ExerciseRole? role,
    String? meta,
    int? restTargetSeconds,
    List<WorkoutSet>? sets,
    bool? changedByAi,
    String? aiChangeDescription,
    String? lastSessionMeta,
    int? weeksInPlan,
    bool? canProgress,
    List<String>? variations,
  }) {
    return Exercise(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      meta: meta ?? this.meta,
      restTargetSeconds: restTargetSeconds ?? this.restTargetSeconds,
      sets: sets ?? this.sets,
      changedByAi: changedByAi ?? this.changedByAi,
      aiChangeDescription: aiChangeDescription ?? this.aiChangeDescription,
      lastSessionMeta: lastSessionMeta ?? this.lastSessionMeta,
      weeksInPlan: weeksInPlan ?? this.weeksInPlan,
      canProgress: canProgress ?? this.canProgress,
      variations: variations ?? this.variations,
    );
  }

  /// This exercise with the "changed by AI" marker removed.
  Exercise withoutAiFlag() {
    return Exercise(
      id: id,
      name: name,
      role: role,
      meta: meta,
      restTargetSeconds: restTargetSeconds,
      sets: sets,
      lastSessionMeta: lastSessionMeta,
      weeksInPlan: weeksInPlan,
      canProgress: canProgress,
      variations: variations,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'role': role.name,
      'meta': meta,
      'restTargetSeconds': restTargetSeconds,
      'sets': sets.map((s) => s.toJson()).toList(),
      'changedByAi': changedByAi,
      'aiChangeDescription': aiChangeDescription,
      'lastSessionMeta': lastSessionMeta,
      'weeksInPlan': weeksInPlan,
      'canProgress': canProgress,
      'variations': variations,
    };
  }

  factory Exercise.fromJson(Map<String, dynamic> json) {
    return Exercise(
      id: json['id'] as String,
      name: json['name'] as String,
      role: ExerciseRoleExtension.fromString(json['role'] as String? ?? 'str'),
      meta: json['meta'] as String,
      restTargetSeconds: json['restTargetSeconds'] as int? ?? 180,
      sets: (json['sets'] as List<dynamic>)
          .map((s) => WorkoutSet.fromJson(s as Map<String, dynamic>))
          .toList(),
      changedByAi: json['changedByAi'] as bool? ?? false,
      aiChangeDescription: json['aiChangeDescription'] as String?,
      lastSessionMeta: json['lastSessionMeta'] as String?,
      weeksInPlan: json['weeksInPlan'] as int? ?? 2,
      canProgress: json['canProgress'] as bool? ?? false,
      variations:
          (json['variations'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );
  }
}

class Workout {
  final String id;
  final String key; // "A", "B", "C"
  final String title; // "Workout A", "Workout B", etc.
  final String subtitle; // "Full Body 3×"
  final int estimatedMinutes;
  final List<Exercise> exercises;

  const Workout({
    required this.id,
    required this.key,
    required this.title,
    this.subtitle = 'Full Body 3×',
    this.estimatedMinutes = 60,
    required this.exercises,
  });

  int get totalSets => exercises.fold(0, (sum, ex) => sum + ex.sets.length);

  int get completedSets => exercises.fold(
    0,
    (sum, ex) => sum + ex.sets.where((s) => s.isCompleted).length,
  );

  Workout copyWith({
    String? id,
    String? key,
    String? title,
    String? subtitle,
    int? estimatedMinutes,
    List<Exercise>? exercises,
  }) {
    return Workout(
      id: id ?? this.id,
      key: key ?? this.key,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      exercises: exercises ?? this.exercises,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'key': key,
      'title': title,
      'subtitle': subtitle,
      'estimatedMinutes': estimatedMinutes,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }

  factory Workout.fromJson(Map<String, dynamic> json) {
    return Workout(
      id: json['id'] as String,
      key: json['key'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String? ?? 'Full Body 3×',
      estimatedMinutes: json['estimatedMinutes'] as int? ?? 60,
      exercises: (json['exercises'] as List<dynamic>)
          .map((e) => Exercise.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// A workout that is in progress. Set progress lives in the saved plan, except
/// for short-on-time sessions, whose adapted workout exists only here.
class ActiveSession {
  final String workoutId;
  final DateTime startedAt;
  final bool shortOnTime;
  final Workout? shortWorkout;
  final DateTime? restStartedAt;
  final int restElapsedSeconds;
  final int restTargetSeconds;
  final bool restRunning;

  const ActiveSession({
    required this.workoutId,
    required this.startedAt,
    this.shortOnTime = false,
    this.shortWorkout,
    this.restStartedAt,
    this.restElapsedSeconds = 0,
    this.restTargetSeconds = 180,
    this.restRunning = false,
  });

  ActiveSession copyWith({
    String? workoutId,
    DateTime? startedAt,
    bool? shortOnTime,
    Workout? shortWorkout,
    DateTime? restStartedAt,
    int? restElapsedSeconds,
    int? restTargetSeconds,
    bool? restRunning,
  }) {
    return ActiveSession(
      workoutId: workoutId ?? this.workoutId,
      startedAt: startedAt ?? this.startedAt,
      shortOnTime: shortOnTime ?? this.shortOnTime,
      shortWorkout: shortWorkout ?? this.shortWorkout,
      restStartedAt: restStartedAt ?? this.restStartedAt,
      restElapsedSeconds: restElapsedSeconds ?? this.restElapsedSeconds,
      restTargetSeconds: restTargetSeconds ?? this.restTargetSeconds,
      restRunning: restRunning ?? this.restRunning,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'workoutId': workoutId,
      'startedAt': startedAt.toIso8601String(),
      'shortOnTime': shortOnTime,
      'shortWorkout': shortWorkout?.toJson(),
      'restStartedAt': restStartedAt?.toIso8601String(),
      'restElapsedSeconds': restElapsedSeconds,
      'restTargetSeconds': restTargetSeconds,
      'restRunning': restRunning,
    };
  }

  factory ActiveSession.fromJson(Map<String, dynamic> json) {
    return ActiveSession(
      workoutId: json['workoutId'] as String,
      startedAt: DateTime.parse(json['startedAt'] as String),
      shortOnTime: json['shortOnTime'] as bool? ?? false,
      shortWorkout: json['shortWorkout'] == null
          ? null
          : Workout.fromJson(json['shortWorkout'] as Map<String, dynamic>),
      restStartedAt: json['restStartedAt'] == null
          ? null
          : DateTime.tryParse(json['restStartedAt'] as String),
      restElapsedSeconds: json['restElapsedSeconds'] as int? ?? 0,
      restTargetSeconds: json['restTargetSeconds'] as int? ?? 180,
      restRunning: json['restRunning'] as bool? ?? false,
    );
  }
}

class Plan {
  final String id;
  final String name;
  final String sourceCitation;
  final String whyFullBody;
  final int currentWeek;
  final int totalWeeks;
  final List<Workout> workouts;

  const Plan({
    required this.id,
    required this.name,
    required this.sourceCitation,
    required this.whyFullBody,
    this.currentWeek = 1,
    this.totalWeeks = 12,
    required this.workouts,
  });

  Plan copyWith({
    String? id,
    String? name,
    String? sourceCitation,
    String? whyFullBody,
    int? currentWeek,
    int? totalWeeks,
    List<Workout>? workouts,
  }) {
    return Plan(
      id: id ?? this.id,
      name: name ?? this.name,
      sourceCitation: sourceCitation ?? this.sourceCitation,
      whyFullBody: whyFullBody ?? this.whyFullBody,
      currentWeek: currentWeek ?? this.currentWeek,
      totalWeeks: totalWeeks ?? this.totalWeeks,
      workouts: workouts ?? this.workouts,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'sourceCitation': sourceCitation,
      'whyFullBody': whyFullBody,
      'currentWeek': currentWeek,
      'totalWeeks': totalWeeks,
      'workouts': workouts.map((w) => w.toJson()).toList(),
    };
  }

  factory Plan.fromJson(Map<String, dynamic> json) {
    return Plan(
      id: json['id'] as String,
      name: json['name'] as String,
      sourceCitation: json['sourceCitation'] as String,
      whyFullBody: json['whyFullBody'] as String,
      currentWeek: json['currentWeek'] as int? ?? 1,
      totalWeeks: json['totalWeeks'] as int? ?? 12,
      workouts: (json['workouts'] as List<dynamic>)
          .map((w) => Workout.fromJson(w as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Who made a [PlanChange]: a connected AI (via MCP) or the app itself.
/// Serialises as 'ai' / 'app' to match `plan_changes.source` on the server.
enum PlanChangeSource { ai, app }

extension PlanChangeSourceExtension on PlanChangeSource {
  static PlanChangeSource fromString(String val) {
    return PlanChangeSource.values.firstWhere(
      (e) => e.name == val.toLowerCase(),
      orElse: () => PlanChangeSource.app,
    );
  }
}

/// One whole-plan edit with enough state to undo it (docs/spec/MVP.md §3.5).
/// Phase 2 builds these from `GET /v1/changes`; [dismissed] is local only.
class PlanChange {
  final String id;
  final PlanChangeSource source;
  final String clientName; // e.g. "Claude"
  final String summary; // human summary shown on the AI change card
  final Plan? before; // null when the change created the first plan (no undo)
  final Plan after;
  final int? version; // server plan version this change produced
  final DateTime createdAt;
  final bool undone;
  final bool dismissed;

  const PlanChange({
    required this.id,
    required this.source,
    required this.clientName,
    required this.summary,
    required this.before,
    required this.after,
    this.version,
    required this.createdAt,
    this.undone = false,
    this.dismissed = false,
  });

  PlanChange copyWith({
    String? id,
    PlanChangeSource? source,
    String? clientName,
    String? summary,
    Plan? before,
    Plan? after,
    int? version,
    DateTime? createdAt,
    bool? undone,
    bool? dismissed,
  }) {
    return PlanChange(
      id: id ?? this.id,
      source: source ?? this.source,
      clientName: clientName ?? this.clientName,
      summary: summary ?? this.summary,
      before: before ?? this.before,
      after: after ?? this.after,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      undone: undone ?? this.undone,
      dismissed: dismissed ?? this.dismissed,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'source': source.name,
      'clientName': clientName,
      'summary': summary,
      'before': before?.toJson(),
      'after': after.toJson(),
      'version': version,
      'createdAt': createdAt.toIso8601String(),
      'undone': undone,
      'dismissed': dismissed,
    };
  }

  factory PlanChange.fromJson(Map<String, dynamic> json) {
    return PlanChange(
      id: json['id'] as String,
      source: PlanChangeSourceExtension.fromString(
        json['source'] as String? ?? 'app',
      ),
      clientName: json['clientName'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      before: json['before'] == null
          ? null
          : Plan.fromJson(json['before'] as Map<String, dynamic>),
      after: Plan.fromJson(json['after'] as Map<String, dynamic>),
      version: json['version'] as int?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      // The server reports `undoneAt` rather than a bool.
      undone: json['undone'] as bool? ?? json['undoneAt'] != null,
      dismissed: json['dismissed'] as bool? ?? false,
    );
  }
}

class CompletedSetLog {
  final String setId;
  final String exerciseId;
  final String exerciseName;
  final int setNumber;
  final double weight;
  final int reps;
  final WeightUnit unit;
  final DateTime completedAt;

  const CompletedSetLog({
    required this.setId,
    required this.exerciseId,
    required this.exerciseName,
    required this.setNumber,
    required this.weight,
    required this.reps,
    required this.unit,
    required this.completedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'setId': setId,
      'exerciseId': exerciseId,
      'exerciseName': exerciseName,
      'setNumber': setNumber,
      'weight': weight,
      'reps': reps,
      'unit': unit.name,
      'completedAt': completedAt.toIso8601String(),
    };
  }

  factory CompletedSetLog.fromJson(Map<String, dynamic> json) {
    return CompletedSetLog(
      setId: json['setId'] as String,
      exerciseId: json['exerciseId'] as String,
      exerciseName: json['exerciseName'] as String,
      setNumber: json['setNumber'] as int,
      weight: (json['weight'] as num).toDouble(),
      reps: json['reps'] as int,
      unit: WeightUnitExtension.fromString(json['unit'] as String? ?? 'kg'),
      completedAt: DateTime.parse(json['completedAt'] as String),
    );
  }
}

class WorkoutSessionLog {
  final String id;
  final String workoutKey;
  final String workoutTitle;
  final DateTime startTime;
  final DateTime endTime;
  final int durationSeconds;
  final double totalVolumeKg;
  final int totalSets;
  final List<CompletedSetLog> completedSets;

  const WorkoutSessionLog({
    required this.id,
    required this.workoutKey,
    required this.workoutTitle,
    required this.startTime,
    required this.endTime,
    required this.durationSeconds,
    required this.totalVolumeKg,
    required this.totalSets,
    required this.completedSets,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'workoutKey': workoutKey,
      'workoutTitle': workoutTitle,
      'startTime': startTime.toIso8601String(),
      'endTime': endTime.toIso8601String(),
      'durationSeconds': durationSeconds,
      'totalVolumeKg': totalVolumeKg,
      'totalSets': totalSets,
      'completedSets': completedSets.map((s) => s.toJson()).toList(),
    };
  }

  factory WorkoutSessionLog.fromJson(Map<String, dynamic> json) {
    return WorkoutSessionLog(
      id: json['id'] as String,
      workoutKey: json['workoutKey'] as String,
      workoutTitle: json['workoutTitle'] as String,
      startTime: DateTime.parse(json['startTime'] as String),
      endTime: DateTime.parse(json['endTime'] as String),
      durationSeconds: json['durationSeconds'] as int,
      totalVolumeKg: (json['totalVolumeKg'] as num).toDouble(),
      totalSets: json['totalSets'] as int,
      completedSets: (json['completedSets'] as List<dynamic>)
          .map((s) => CompletedSetLog.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ConnectedAi {
  final String id;
  final String name;
  final String lastUsed;
  final bool canRead;
  final bool canWrite;

  const ConnectedAi({
    required this.id,
    required this.name,
    required this.lastUsed,
    this.canRead = true,
    this.canWrite = true,
  });

  ConnectedAi copyWith({
    String? id,
    String? name,
    String? lastUsed,
    bool? canRead,
    bool? canWrite,
  }) {
    return ConnectedAi(
      id: id ?? this.id,
      name: name ?? this.name,
      lastUsed: lastUsed ?? this.lastUsed,
      canRead: canRead ?? this.canRead,
      canWrite: canWrite ?? this.canWrite,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'lastUsed': lastUsed,
      'canRead': canRead,
      'canWrite': canWrite,
    };
  }

  factory ConnectedAi.fromJson(Map<String, dynamic> json) {
    return ConnectedAi(
      id: json['id'] as String,
      name: json['name'] as String,
      lastUsed: json['lastUsed'] as String? ?? 'recently',
      canRead: json['canRead'] as bool? ?? true,
      canWrite: json['canWrite'] as bool? ?? true,
    );
  }
}

class LoggedSet {
  final String id;
  final double weight;
  final int reps;
  final String? customRepsLabel; // e.g. "10/side"

  const LoggedSet({
    required this.id,
    required this.weight,
    required this.reps,
    this.customRepsLabel,
  });

  String get displayString {
    if (customRepsLabel != null) {
      return customRepsLabel!;
    }
    if (weight == 0) {
      return '$reps';
    }
    final formattedWeight = weight % 1 == 0
        ? weight.toInt().toString()
        : weight.toString();
    return '$formattedWeight×$reps';
  }

  LoggedSet copyWith({
    String? id,
    double? weight,
    int? reps,
    String? customRepsLabel,
  }) {
    return LoggedSet(
      id: id ?? this.id,
      weight: weight ?? this.weight,
      reps: reps ?? this.reps,
      customRepsLabel: customRepsLabel ?? this.customRepsLabel,
    );
  }
}

class LoggedExercise {
  final String id;
  final String name;
  final String? prBadge; // e.g. "PR 118"
  final List<LoggedSet> sets;

  const LoggedExercise({
    required this.id,
    required this.name,
    this.prBadge,
    required this.sets,
  });

  LoggedExercise copyWith({
    String? id,
    String? name,
    String? prBadge,
    List<LoggedSet>? sets,
  }) {
    return LoggedExercise(
      id: id ?? this.id,
      name: name ?? this.name,
      prBadge: prBadge ?? this.prBadge,
      sets: sets ?? this.sets,
    );
  }
}

class PastSession {
  final String id;
  final DateTime date;
  final String workoutKey; // "A", "B", "C"
  final String workoutTitle; // "Workout A"
  final int durationMinutes;
  final String timeRange; // "07:12–08:06"
  final int totalSets;
  final double totalVolumeKg;
  final int prCount;
  final List<LoggedExercise> exercises;

  const PastSession({
    required this.id,
    required this.date,
    required this.workoutKey,
    required this.workoutTitle,
    required this.durationMinutes,
    required this.timeRange,
    required this.totalSets,
    required this.totalVolumeKg,
    this.prCount = 0,
    required this.exercises,
  });

  /// Derives calendar / day-log entries from real session logs, oldest first.
  /// A PR badge marks an exercise whose best e1RM (sets of <=5 reps) beats
  /// everything logged earlier for the same exercise name. A date-range query
  /// passes the best before the range in [priorBestByName].
  static List<PastSession> fromLogs(
    List<WorkoutSessionLog> logs, {
    Map<String, double> priorBestByName = const {},
  }) {
    final sorted = List<WorkoutSessionLog>.from(logs)
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final bestByName = <String, double>{...priorBestByName};
    final sessions = <PastSession>[];
    String two(int n) => n.toString().padLeft(2, '0');
    String clock(DateTime t) => '${two(t.hour)}:${two(t.minute)}';

    for (final log in sorted) {
      final byExercise = <String, List<CompletedSetLog>>{};
      for (final s in log.completedSets) {
        byExercise.putIfAbsent(s.exerciseId, () => []).add(s);
      }
      var prCount = 0;
      final exercises = <LoggedExercise>[];
      final sessionBest = <String, double>{};
      for (final entry in byExercise.entries) {
        final name = entry.value.first.exerciseName;
        var best = 0.0;
        for (final s in entry.value) {
          if (s.reps > 5) continue;
          final e1rm = DomainCalculations.calculateE1RM(
            weight: s.weight,
            reps: s.reps,
          );
          if (e1rm > best) best = e1rm;
        }
        String? badge;
        final prior = bestByName[name];
        if (prior != null && best > prior) {
          badge = 'PR ${best.round()}';
          prCount++;
        }
        if (best > (sessionBest[name] ?? 0)) sessionBest[name] = best;
        exercises.add(
          LoggedExercise(
            id: entry.key,
            name: name,
            prBadge: badge,
            sets: entry.value
                .map(
                  (s) => LoggedSet(id: s.setId, weight: s.weight, reps: s.reps),
                )
                .toList(),
          ),
        );
      }
      sessionBest.forEach((name, best) {
        if (best > (bestByName[name] ?? 0)) bestByName[name] = best;
      });
      sessions.add(
        PastSession(
          id: log.id,
          date: log.startTime,
          workoutKey: log.workoutKey,
          workoutTitle: log.workoutTitle,
          durationMinutes: (log.durationSeconds / 60).round(),
          timeRange: '${clock(log.startTime)}–${clock(log.endTime)}',
          totalSets: log.totalSets,
          totalVolumeKg: log.totalVolumeKg,
          prCount: prCount,
          exercises: exercises,
        ),
      );
    }
    return sessions;
  }

  /// Writes this session's edited set values back onto [log].
  WorkoutSessionLog applyTo(WorkoutSessionLog log) {
    final edited = <String, LoggedSet>{
      for (final ex in exercises)
        for (final s in ex.sets) s.id: s,
    };
    var volume = 0.0;
    final sets = log.completedSets.map((c) {
      final e = edited[c.setId];
      final weight = e?.weight ?? c.weight;
      final reps = e?.reps ?? c.reps;
      volume += weight * reps;
      return CompletedSetLog(
        setId: c.setId,
        exerciseId: c.exerciseId,
        exerciseName: c.exerciseName,
        setNumber: c.setNumber,
        weight: weight,
        reps: reps,
        unit: c.unit,
        completedAt: c.completedAt,
      );
    }).toList();
    return WorkoutSessionLog(
      id: log.id,
      workoutKey: log.workoutKey,
      workoutTitle: log.workoutTitle,
      startTime: log.startTime,
      endTime: log.endTime,
      durationSeconds: log.durationSeconds,
      totalVolumeKg: volume,
      totalSets: sets.length,
      completedSets: sets,
    );
  }

  PastSession copyWith({
    String? id,
    DateTime? date,
    String? workoutKey,
    String? workoutTitle,
    int? durationMinutes,
    String? timeRange,
    int? totalSets,
    double? totalVolumeKg,
    int? prCount,
    List<LoggedExercise>? exercises,
  }) {
    return PastSession(
      id: id ?? this.id,
      date: date ?? this.date,
      workoutKey: workoutKey ?? this.workoutKey,
      workoutTitle: workoutTitle ?? this.workoutTitle,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      timeRange: timeRange ?? this.timeRange,
      totalSets: totalSets ?? this.totalSets,
      totalVolumeKg: totalVolumeKg ?? this.totalVolumeKg,
      prCount: prCount ?? this.prCount,
      exercises: exercises ?? this.exercises,
    );
  }
}

enum MuscleGroup { chest, back, shoulders, quads, hamsGlutes, rotation }

/// Best estimated 1RM for one exercise, with the change since the previous
/// session that included it (null when there is nothing to compare with).
class E1rmEntry {
  final String exerciseName;
  final double e1rmKg;
  final double? deltaKg;

  const E1rmEntry({
    required this.exerciseName,
    required this.e1rmKg,
    this.deltaKg,
  });
}

/// Domain math helpers
class DomainCalculations {
  DomainCalculations._();

  /// Rough muscle group for an exercise, by name. Null when unknown.
  static MuscleGroup? muscleGroupFor(String exerciseName) {
    final n = exerciseName.toLowerCase();
    bool has(List<String> words) => words.any(n.contains);
    if (has(['rotation', 'woodchop', 'pallof', 'twist', 'landmine'])) {
      return MuscleGroup.rotation;
    }
    if (has(['bench', 'chest', 'fly', 'push-up', 'pushup', 'dip'])) {
      return MuscleGroup.chest;
    }
    if (has(['overhead', 'shoulder', 'lateral raise', 'ohp', 'face pull'])) {
      return MuscleGroup.shoulders;
    }
    if (has(['row', 'pull-up', 'pullup', 'chin', 'pulldown', 'lat '])) {
      return MuscleGroup.back;
    }
    if (has(['squat', 'leg press', 'lunge', 'leg extension', 'split'])) {
      return MuscleGroup.quads;
    }
    if (has([
      'deadlift',
      'rdl',
      'hamstring',
      'leg curl',
      'glute',
      'hip thrust',
    ])) {
      return MuscleGroup.hamsGlutes;
    }
    return null;
  }

  /// Epley formula: w * (1 + reps / 30)
  /// As specified in ARCHIVE.md: "PR = estimated 1RM only, Epley formula w * (1 + reps/30), counted from sets of <=5 reps"
  static double calculateE1RM({required double weight, required int reps}) {
    if (reps <= 0 || weight <= 0) return 0.0;
    return weight * (1.0 + (reps / 30.0));
  }

  /// Round weight to the nearest plate (2.5 kg or 5 lb)
  static double roundToNearestPlate(
    double weight, {
    WeightUnit unit = WeightUnit.kg,
  }) {
    final step = unit == WeightUnit.kg ? 2.5 : 5.0;
    if (step <= 0) return weight;
    return (weight / step).round() * step;
  }

  /// Calculate progression weight given base weight, percentage increase, and unit
  static double calculateProgressionWeight({
    required double baseWeight,
    required double percentIncrease,
    WeightUnit unit = WeightUnit.kg,
  }) {
    final raw = baseWeight * (1.0 + (percentIncrease / 100.0));
    return roundToNearestPlate(raw, unit: unit);
  }

  /// Turn 10e: Light lift step warning.
  /// If 2.5kg plate jump is >5% of working weight, recommend "+1 rep instead" or smaller plate.
  static bool isPlateStepOverFivePercent({
    required double workingWeight,
    WeightUnit unit = WeightUnit.kg,
  }) {
    if (workingWeight <= 0) return false;
    final step = unit == WeightUnit.kg ? 2.5 : 5.0;
    return (step / workingWeight) > 0.05;
  }

  /// Turn 10f: Coming back after 14+ days break.
  /// Returns true if last logged workout was >= 14 days ago relative to [now].
  static bool isReturningAfterBreak({
    required DateTime? lastWorkoutDate,
    required DateTime now,
    int thresholdDays = 14,
  }) {
    if (lastWorkoutDate == null) return false;
    final diff = now.difference(lastWorkoutDate).inDays;
    return diff >= thresholdDays;
  }

  /// Turn 10d: Check if lifter has skipped deload.
  /// If lifter trains past week 6 without a deload (e.g. currentWeek > 6).
  static bool isSkippedDeload({required int currentWeek, int deloadWeek = 6}) {
    return currentWeek > deloadWeek;
  }

  /// Turn 10c: Rapid plan change alert / churn warning.
  /// True if 3 or more exercises have changed recently (e.g. within 7 days).
  static bool isRapidPlanChange({
    required int changesCount,
    int threshold = 3,
  }) {
    return changesCount >= threshold;
  }

  /// Turn 10b: Strength set started before 3:00 (180s) rest elapsed.
  /// Only applies to STR exercise role.
  static bool isEarlyStrengthSet({
    required ExerciseRole role,
    required int restElapsedSeconds,
    int targetRestSeconds = 180,
  }) {
    if (role != ExerciseRole.str) return false;
    return restElapsedSeconds < targetRestSeconds;
  }
}

/// Turn 11: Notification Preferences & Quiet Hours model
class NotificationPreferences {
  final bool newAiPlan;
  final bool planEditedSummary;
  final bool timeToProgress;
  final bool restTimerCompletion;
  final bool quietHoursEnabled;
  final int quietHoursStartHour; // e.g. 22 (22:00)
  final int quietHoursStartMinute; // e.g. 0
  final int quietHoursEndHour; // e.g. 7 (07:00)
  final int quietHoursEndMinute; // e.g. 0

  const NotificationPreferences({
    this.newAiPlan = true,
    this.planEditedSummary = true,
    this.timeToProgress = true,
    this.restTimerCompletion = true,
    this.quietHoursEnabled = true,
    this.quietHoursStartHour = 22,
    this.quietHoursStartMinute = 0,
    this.quietHoursEndHour = 7,
    this.quietHoursEndMinute = 0,
  });

  NotificationPreferences copyWith({
    bool? newAiPlan,
    bool? planEditedSummary,
    bool? timeToProgress,
    bool? restTimerCompletion,
    bool? quietHoursEnabled,
    int? quietHoursStartHour,
    int? quietHoursStartMinute,
    int? quietHoursEndHour,
    int? quietHoursEndMinute,
  }) {
    return NotificationPreferences(
      newAiPlan: newAiPlan ?? this.newAiPlan,
      planEditedSummary: planEditedSummary ?? this.planEditedSummary,
      timeToProgress: timeToProgress ?? this.timeToProgress,
      restTimerCompletion: restTimerCompletion ?? this.restTimerCompletion,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStartHour: quietHoursStartHour ?? this.quietHoursStartHour,
      quietHoursStartMinute:
          quietHoursStartMinute ?? this.quietHoursStartMinute,
      quietHoursEndHour: quietHoursEndHour ?? this.quietHoursEndHour,
      quietHoursEndMinute: quietHoursEndMinute ?? this.quietHoursEndMinute,
    );
  }

  String get quietHoursRangeDisplay {
    final startH = quietHoursStartHour.toString().padLeft(2, '0');
    final startM = quietHoursStartMinute.toString().padLeft(2, '0');
    final endH = quietHoursEndHour.toString().padLeft(2, '0');
    final endM = quietHoursEndMinute.toString().padLeft(2, '0');
    return '$startH:$startM to $endH:$endM';
  }

  Map<String, dynamic> toJson() {
    return {
      'newAiPlan': newAiPlan,
      'planEditedSummary': planEditedSummary,
      'timeToProgress': timeToProgress,
      'restTimerCompletion': restTimerCompletion,
      'quietHoursEnabled': quietHoursEnabled,
      'quietHoursStartHour': quietHoursStartHour,
      'quietHoursStartMinute': quietHoursStartMinute,
      'quietHoursEndHour': quietHoursEndHour,
      'quietHoursEndMinute': quietHoursEndMinute,
    };
  }

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      newAiPlan: json['newAiPlan'] as bool? ?? true,
      planEditedSummary: json['planEditedSummary'] as bool? ?? true,
      timeToProgress: json['timeToProgress'] as bool? ?? true,
      restTimerCompletion: json['restTimerCompletion'] as bool? ?? true,
      quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? true,
      quietHoursStartHour: json['quietHoursStartHour'] as int? ?? 22,
      quietHoursStartMinute: json['quietHoursStartMinute'] as int? ?? 0,
      quietHoursEndHour: json['quietHoursEndHour'] as int? ?? 7,
      quietHoursEndMinute: json['quietHoursEndMinute'] as int? ?? 0,
    );
  }
}

/// Turn 7: Subscription tiers and billing cycles
enum SubscriptionTier { free, trial, pro, coach }

extension SubscriptionTierExtension on SubscriptionTier {
  String get label {
    switch (this) {
      case SubscriptionTier.free:
        return 'Free';
      case SubscriptionTier.trial:
        return 'Pro trial';
      case SubscriptionTier.pro:
        return 'Pro';
      case SubscriptionTier.coach:
        return 'Coach';
    }
  }

  bool get hasProAccess =>
      this == SubscriptionTier.trial ||
      this == SubscriptionTier.pro ||
      this == SubscriptionTier.coach;
  bool get isCoach => this == SubscriptionTier.coach;
  bool get isFree => this == SubscriptionTier.free;
}

enum BillingCycle { monthly, yearly }

/// The server's answer to "what is this account allowed to do". The app never
/// invents a tier: `GET /v1/entitlement` is the source of truth once the device
/// has an account, and the store receipt is checked before Pro is granted.
class Entitlement {
  final SubscriptionTier tier;
  final DateTime? trialEndsAt;
  final DateTime? periodEndsAt;
  final bool canWrite;
  final bool trialAvailable;

  const Entitlement({
    required this.tier,
    this.trialEndsAt,
    this.periodEndsAt,
    this.canWrite = false,
    this.trialAvailable = true,
  });

  static const Entitlement free = Entitlement(tier: SubscriptionTier.free);

  bool get hasProAccess => tier.hasProAccess;

  Map<String, dynamic> toJson() {
    return {
      'tier': tier.name,
      'trialEndsAt': trialEndsAt?.toIso8601String(),
      'periodEndsAt': periodEndsAt?.toIso8601String(),
      'canWrite': canWrite,
      'trialAvailable': trialAvailable,
    };
  }

  factory Entitlement.fromJson(Map<String, dynamic> json) {
    final tier = switch (json['tier']) {
      'pro' => SubscriptionTier.pro,
      'trial' => SubscriptionTier.trial,
      _ => SubscriptionTier.free,
    };
    return Entitlement(
      tier: tier,
      trialEndsAt: _parseDate(json['trialEndsAt']),
      periodEndsAt: _parseDate(json['periodEndsAt']),
      canWrite: json['canWrite'] as bool? ?? tier.hasProAccess,
      trialAvailable: json['trialAvailable'] as bool? ?? true,
    );
  }

  static DateTime? _parseDate(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}

class SubscriptionInfo {
  final SubscriptionTier tier;
  final BillingCycle billingCycle;
  final DateTime? trialStartDate;
  final DateTime? trialEndsAt;
  final int trialDaysTotal;
  final DateTime? renewalDate;
  final double monthlyPrice;
  final double yearlyPrice;
  final int coachSeatsTotal;

  const SubscriptionInfo({
    this.tier = SubscriptionTier.free,
    this.billingCycle = BillingCycle.yearly,
    this.trialStartDate,
    this.trialEndsAt,
    this.trialDaysTotal = 7,
    this.renewalDate,
    this.monthlyPrice = 4.99,
    this.yearlyPrice = 29.99,
    this.coachSeatsTotal = 20,
  });

  /// Days left, counted from the server's trial end when it is known.
  int get trialDaysRemaining {
    final ends = trialEndsAt;
    if (ends != null) {
      final hours = ends.difference(DateTime.now()).inHours;
      if (hours <= 0) return 0;
      return (hours / 24).ceil().clamp(0, trialDaysTotal);
    }
    return (trialDaysTotal - trialDayCurrent).clamp(0, trialDaysTotal);
  }

  int get trialDayCurrent {
    if (trialEndsAt != null) {
      return (trialDaysTotal - trialDaysRemaining + 1).clamp(1, trialDaysTotal);
    }
    if (trialStartDate == null) return 1;
    final diff = DateTime.now().difference(trialStartDate!).inDays + 1;
    if (diff < 1) return 1;
    if (diff > trialDaysTotal) return trialDaysTotal;
    return diff;
  }

  SubscriptionInfo copyWith({
    SubscriptionTier? tier,
    BillingCycle? billingCycle,
    DateTime? trialStartDate,
    DateTime? trialEndsAt,
    int? trialDaysTotal,
    DateTime? renewalDate,
    double? monthlyPrice,
    double? yearlyPrice,
    int? coachSeatsTotal,
  }) {
    return SubscriptionInfo(
      tier: tier ?? this.tier,
      billingCycle: billingCycle ?? this.billingCycle,
      trialStartDate: trialStartDate ?? this.trialStartDate,
      trialEndsAt: trialEndsAt ?? this.trialEndsAt,
      trialDaysTotal: trialDaysTotal ?? this.trialDaysTotal,
      renewalDate: renewalDate ?? this.renewalDate,
      monthlyPrice: monthlyPrice ?? this.monthlyPrice,
      yearlyPrice: yearlyPrice ?? this.yearlyPrice,
      coachSeatsTotal: coachSeatsTotal ?? this.coachSeatsTotal,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'tier': tier.name,
      'billingCycle': billingCycle.name,
      'trialStartDate': trialStartDate?.toIso8601String(),
      'trialEndsAt': trialEndsAt?.toIso8601String(),
      'trialDaysTotal': trialDaysTotal,
      'renewalDate': renewalDate?.toIso8601String(),
      'monthlyPrice': monthlyPrice,
      'yearlyPrice': yearlyPrice,
      'coachSeatsTotal': coachSeatsTotal,
    };
  }

  factory SubscriptionInfo.fromJson(Map<String, dynamic> json) {
    return SubscriptionInfo(
      tier: SubscriptionTier.values.firstWhere(
        (t) => t.name == json['tier'],
        orElse: () => SubscriptionTier.free,
      ),
      billingCycle: BillingCycle.values.firstWhere(
        (b) => b.name == json['billingCycle'],
        orElse: () => BillingCycle.yearly,
      ),
      trialStartDate: json['trialStartDate'] != null
          ? DateTime.tryParse(json['trialStartDate'] as String)
          : null,
      trialEndsAt: json['trialEndsAt'] != null
          ? DateTime.tryParse(json['trialEndsAt'] as String)
          : null,
      trialDaysTotal: json['trialDaysTotal'] as int? ?? 7,
      renewalDate: json['renewalDate'] != null
          ? DateTime.tryParse(json['renewalDate'] as String)
          : null,
      monthlyPrice: (json['monthlyPrice'] as num?)?.toDouble() ?? 4.99,
      yearlyPrice: (json['yearlyPrice'] as num?)?.toDouble() ?? 29.99,
      coachSeatsTotal: json['coachSeatsTotal'] as int? ?? 20,
    );
  }
}

/// Turn 7i: Inactive held AI change for Free tier lifters
class HeldAiEdit {
  final String id;
  final String aiName;
  final String summary;
  final String details;
  final DateTime timestamp;

  const HeldAiEdit({
    required this.id,
    required this.aiName,
    required this.summary,
    required this.details,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'aiName': aiName,
      'summary': summary,
      'details': details,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory HeldAiEdit.fromJson(Map<String, dynamic> json) {
    return HeldAiEdit(
      id: json['id'] as String,
      aiName: json['aiName'] as String,
      summary: json['summary'] as String,
      details: json['details'] as String,
      timestamp:
          DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  /// `GET /v1/held-edits` returns the AI name, a one-line summary and the
  /// rationale; the app card shows all three.
  factory HeldAiEdit.fromServerJson(Map<String, dynamic> json) {
    return HeldAiEdit(
      id: json['id'] as String,
      aiName: json['clientName'] as String? ?? 'AI',
      summary: json['summary'] as String? ?? 'Plan change',
      details: json['rationale'] as String? ?? '',
      timestamp:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Turn 8: Coach Client Status
enum ClientStatus { active, pendingInvite, left }

/// Turn 8c: Review Client Changes (Keep / Revert)
enum ChangeReviewStatus { pending, kept, reverted }

class ClientChangeItem {
  final String id;
  final String workoutKey; // "Workout A"
  final String changeType; // "weight", "swap", "sets"
  final String exerciseName;
  final String beforeText; // "4×4 · 50 kg" or "Bulgarian split squat"
  final String afterText; // "4×4 · 52.5 kg (+5%)" or "Walking lunge 3×10/leg"
  final String?
  guardrailTip; // Amber warning/guardrail explanation if applicable
  final ChangeReviewStatus reviewStatus;
  final String dayLabel; // e.g. "Mon"

  const ClientChangeItem({
    required this.id,
    required this.workoutKey,
    required this.changeType,
    required this.exerciseName,
    required this.beforeText,
    required this.afterText,
    this.guardrailTip,
    this.reviewStatus = ChangeReviewStatus.pending,
    this.dayLabel = 'Mon',
  });

  ClientChangeItem copyWith({
    String? id,
    String? workoutKey,
    String? changeType,
    String? exerciseName,
    String? beforeText,
    String? afterText,
    String? guardrailTip,
    ChangeReviewStatus? reviewStatus,
    String? dayLabel,
  }) {
    return ClientChangeItem(
      id: id ?? this.id,
      workoutKey: workoutKey ?? this.workoutKey,
      changeType: changeType ?? this.changeType,
      exerciseName: exerciseName ?? this.exerciseName,
      beforeText: beforeText ?? this.beforeText,
      afterText: afterText ?? this.afterText,
      guardrailTip: guardrailTip ?? this.guardrailTip,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      dayLabel: dayLabel ?? this.dayLabel,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'workoutKey': workoutKey,
      'changeType': changeType,
      'exerciseName': exerciseName,
      'beforeText': beforeText,
      'afterText': afterText,
      'guardrailTip': guardrailTip,
      'reviewStatus': reviewStatus.name,
      'dayLabel': dayLabel,
    };
  }

  factory ClientChangeItem.fromJson(Map<String, dynamic> json) {
    return ClientChangeItem(
      id: json['id'] as String,
      workoutKey: json['workoutKey'] as String,
      changeType: json['changeType'] as String,
      exerciseName: json['exerciseName'] as String,
      beforeText: json['beforeText'] as String,
      afterText: json['afterText'] as String,
      guardrailTip: json['guardrailTip'] as String?,
      reviewStatus: ChangeReviewStatus.values.firstWhere(
        (s) => s.name == json['reviewStatus'],
        orElse: () => ChangeReviewStatus.pending,
      ),
      dayLabel: json['dayLabel'] as String? ?? 'Mon',
    );
  }
}

/// Turn 8a/8b: Coach Client Model
class CoachClient {
  final String id;
  final String name;
  final String initials;
  final String activePlanName;
  final int blockCurrentWeek;
  final int blockTotalWeeks;
  final String lastTrainedDate; // "today", "yesterday", "8 days ago"
  final ClientStatus status;
  final String? amberFlag; // e.g. "3 missed", "no deload"
  final List<ClientChangeItem> changesToReview;
  final int blockSessionsDone;
  final int blockSessionsTotal;
  final int prsThisWeek;
  final List<String> recentLogsSummary;

  const CoachClient({
    required this.id,
    required this.name,
    required this.initials,
    required this.activePlanName,
    this.blockCurrentWeek = 4,
    this.blockTotalWeeks = 12,
    required this.lastTrainedDate,
    this.status = ClientStatus.active,
    this.amberFlag,
    this.changesToReview = const [],
    this.blockSessionsDone = 10,
    this.blockSessionsTotal = 11,
    this.prsThisWeek = 2,
    this.recentLogsSummary = const [],
  });

  bool get hasChangesToReview =>
      changesToReview.any((c) => c.reviewStatus == ChangeReviewStatus.pending);
  int get pendingChangesCount => changesToReview
      .where((c) => c.reviewStatus == ChangeReviewStatus.pending)
      .length;

  CoachClient copyWith({
    String? id,
    String? name,
    String? initials,
    String? activePlanName,
    int? blockCurrentWeek,
    int? blockTotalWeeks,
    String? lastTrainedDate,
    ClientStatus? status,
    String? amberFlag,
    List<ClientChangeItem>? changesToReview,
    int? blockSessionsDone,
    int? blockSessionsTotal,
    int? prsThisWeek,
    List<String>? recentLogsSummary,
  }) {
    return CoachClient(
      id: id ?? this.id,
      name: name ?? this.name,
      initials: initials ?? this.initials,
      activePlanName: activePlanName ?? this.activePlanName,
      blockCurrentWeek: blockCurrentWeek ?? this.blockCurrentWeek,
      blockTotalWeeks: blockTotalWeeks ?? this.blockTotalWeeks,
      lastTrainedDate: lastTrainedDate ?? this.lastTrainedDate,
      status: status ?? this.status,
      amberFlag: amberFlag ?? this.amberFlag,
      changesToReview: changesToReview ?? this.changesToReview,
      blockSessionsDone: blockSessionsDone ?? this.blockSessionsDone,
      blockSessionsTotal: blockSessionsTotal ?? this.blockSessionsTotal,
      prsThisWeek: prsThisWeek ?? this.prsThisWeek,
      recentLogsSummary: recentLogsSummary ?? this.recentLogsSummary,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'initials': initials,
      'activePlanName': activePlanName,
      'blockCurrentWeek': blockCurrentWeek,
      'blockTotalWeeks': blockTotalWeeks,
      'lastTrainedDate': lastTrainedDate,
      'status': status.name,
      'amberFlag': amberFlag,
      'changesToReview': changesToReview.map((c) => c.toJson()).toList(),
      'blockSessionsDone': blockSessionsDone,
      'blockSessionsTotal': blockSessionsTotal,
      'prsThisWeek': prsThisWeek,
      'recentLogsSummary': recentLogsSummary,
    };
  }

  factory CoachClient.fromJson(Map<String, dynamic> json) {
    return CoachClient(
      id: json['id'] as String,
      name: json['name'] as String,
      initials: json['initials'] as String,
      activePlanName: json['activePlanName'] as String,
      blockCurrentWeek: json['blockCurrentWeek'] as int? ?? 4,
      blockTotalWeeks: json['blockTotalWeeks'] as int? ?? 12,
      lastTrainedDate: json['lastTrainedDate'] as String,
      status: ClientStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => ClientStatus.active,
      ),
      amberFlag: json['amberFlag'] as String?,
      changesToReview:
          (json['changesToReview'] as List<dynamic>?)
              ?.map((c) => ClientChangeItem.fromJson(c as Map<String, dynamic>))
              .toList() ??
          const [],
      blockSessionsDone: json['blockSessionsDone'] as int? ?? 10,
      blockSessionsTotal: json['blockSessionsTotal'] as int? ?? 11,
      prsThisWeek: json['prsThisWeek'] as int? ?? 0,
      recentLogsSummary:
          (json['recentLogsSummary'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );
  }
}

/// Turn 8f/8g: Client perspective of Coach relationship
class ClientCoachRelationship {
  final bool hasCoach;
  final String coachName;
  final String coachInitials;
  final String coachingSinceDate; // e.g. "Sep 2"
  final List<String> recentCoachActions; // e.g. ["Kept your bench +2.5 kg", "Reverted lunge → split squat"]
  final List<String>
  appliedCoachChanges; // Changes applied by coach or pending review

  const ClientCoachRelationship({
    this.hasCoach = false,
    this.coachName = 'Alex Kim',
    this.coachInitials = 'AK',
    this.coachingSinceDate = 'Sep 2',
    this.recentCoachActions = const [],
    this.appliedCoachChanges = const [],
  });

  ClientCoachRelationship copyWith({
    bool? hasCoach,
    String? coachName,
    String? coachInitials,
    String? coachingSinceDate,
    List<String>? recentCoachActions,
    List<String>? appliedCoachChanges,
  }) {
    return ClientCoachRelationship(
      hasCoach: hasCoach ?? this.hasCoach,
      coachName: coachName ?? this.coachName,
      coachInitials: coachInitials ?? this.coachInitials,
      coachingSinceDate: coachingSinceDate ?? this.coachingSinceDate,
      recentCoachActions: recentCoachActions ?? this.recentCoachActions,
      appliedCoachChanges: appliedCoachChanges ?? this.appliedCoachChanges,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'hasCoach': hasCoach,
      'coachName': coachName,
      'coachInitials': coachInitials,
      'coachingSinceDate': coachingSinceDate,
      'recentCoachActions': recentCoachActions,
      'appliedCoachChanges': appliedCoachChanges,
    };
  }

  factory ClientCoachRelationship.fromJson(Map<String, dynamic> json) {
    return ClientCoachRelationship(
      hasCoach: json['hasCoach'] as bool? ?? false,
      coachName: json['coachName'] as String? ?? 'Alex Kim',
      coachInitials: json['coachInitials'] as String? ?? 'AK',
      coachingSinceDate: json['coachingSinceDate'] as String? ?? 'Sep 2',
      recentCoachActions:
          (json['recentCoachActions'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      appliedCoachChanges:
          (json['appliedCoachChanges'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );
  }
}
