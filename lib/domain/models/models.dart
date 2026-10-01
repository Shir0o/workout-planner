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

  double toKg(double value) {
    if (this == WeightUnit.kg) return value;
    return value / 2.20462;
  }

  double toLb(double value) {
    if (this == WeightUnit.lb) return value;
    return value * 2.20462;
  }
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
    this.currentWeek = 2,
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
}

/// Domain math helpers
class DomainCalculations {
  DomainCalculations._();

  /// Epley formula: w * (1 + reps / 30)
  /// As specified in ARCHIVE.md: "PR = estimated 1RM only, Epley formula w * (1 + reps/30), counted from sets of <=5 reps"
  static double calculateE1RM({required double weight, required int reps}) {
    if (reps <= 0 || weight <= 0) return 0.0;
    return weight * (1.0 + (reps / 30.0));
  }
}
