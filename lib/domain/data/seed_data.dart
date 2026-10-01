import '../models/models.dart';

class SeedData {
  SeedData._();

  static Plan createGalpinFullBodyPlan() {
    return Plan(
      id: 'galpin-full-body-3x',
      name: 'Full Body 3×',
      sourceCitation: 'Optimal Protocols to Build Strength & Grow Muscles, Dr. Andy Galpin, Huberman Lab Guest Series, Ep. 2 of 6 (Jan 2023)',
      whyFullBody: 'Miss a day and no muscle waits long · heavy lifts first · then volume at ~2 reps in reserve · balance push/pull/squat/hinge/rotation · legs as many sets as upper body · tempo 3-1-1',
      currentWeek: 2,
      totalWeeks: 12,
      workouts: [_createWorkoutA(), _createWorkoutB(), _createWorkoutC()],
    );
  }

  static Workout _createWorkoutA() {
    return Workout(
      id: 'workout-a',
      key: 'A',
      title: 'Workout A',
      subtitle: 'Full Body 3×',
      estimatedMinutes: 60,
      exercises: [
        Exercise(
          id: 'a-sq',
          name: 'Back squat',
          role: ExerciseRole.str,
          meta: '4×4 · 100 kg',
          restTargetSeconds: 180,
          sets: List.generate(
            4,
            (i) => WorkoutSet(
              id: 'a-sq-$i',
              setNumber: i + 1,
              targetWeight: 100.0,
              targetReps: 4,
            ),
          ),
          lastSessionMeta: 'last: 95×4',
        ),
        Exercise(
          id: 'a-bp',
          name: 'Bench press',
          role: ExerciseRole.str,
          meta: '4×4 · 80 kg',
          restTargetSeconds: 180,
          sets: List.generate(
            4,
            (i) => WorkoutSet(
              id: 'a-bp-$i',
              setNumber: i + 1,
              targetWeight: 80.0,
              targetReps: 4,
            ),
          ),
          lastSessionMeta: 'last: 77.5×4',
        ),
        Exercise(
          id: 'a-row',
          name: 'Chest-supported row',
          role: ExerciseRole.hyp,
          meta: '3×10 · 30 kg',
          restTargetSeconds: 120,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'a-row-$i',
              setNumber: i + 1,
              targetWeight: 30.0,
              targetReps: 10,
            ),
          ),
        ),
        Exercise(
          id: 'a-bss',
          name: 'Bulgarian split squat',
          role: ExerciseRole.hyp,
          meta: '3×10/leg · 20 kg',
          restTargetSeconds: 120,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'a-bss-$i',
              setNumber: i + 1,
              targetWeight: 20.0,
              targetReps: 10,
            ),
          ),
        ),
        Exercise(
          id: 'a-rot',
          name: 'Cable woodchop',
          role: ExerciseRole.rot,
          meta: '3×10/side · 15 kg',
          restTargetSeconds: 90,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'a-rot-$i',
              setNumber: i + 1,
              targetWeight: 15.0,
              targetReps: 10,
            ),
          ),
        ),
      ],
    );
  }

  static Workout _createWorkoutB() {
    return Workout(
      id: 'workout-b',
      key: 'B',
      title: 'Workout B',
      subtitle: 'Full Body 3×',
      estimatedMinutes: 60,
      exercises: [
        Exercise(
          id: 'b-dl',
          name: 'Trap-bar deadlift',
          role: ExerciseRole.str,
          meta: '4×4 · 120 kg',
          restTargetSeconds: 180,
          sets: List.generate(
            4,
            (i) => WorkoutSet(
              id: 'b-dl-$i',
              setNumber: i + 1,
              targetWeight: 120.0,
              targetReps: 4,
            ),
          ),
          lastSessionMeta: 'last: 115×4',
        ),
        Exercise(
          id: 'b-ohp',
          name: 'Close-grip press',
          role: ExerciseRole.str,
          meta: '4×4 · 50 kg',
          restTargetSeconds: 180,
          changedByAi: true,
          aiChangeDescription:
              'Overhead press 4×4 → close-grip press 4×4. Same weight, 50 kg.',
          sets: List.generate(
            4,
            (i) => WorkoutSet(
              id: 'b-ohp-$i',
              setNumber: i + 1,
              targetWeight: 50.0,
              targetReps: 4,
            ),
          ),
          lastSessionMeta: 'last: 50×4',
        ),
        Exercise(
          id: 'b-lat',
          name: 'Lat pulldown',
          role: ExerciseRole.hyp,
          meta: '3×10 · 60 kg',
          restTargetSeconds: 120,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'b-lat-$i',
              setNumber: i + 1,
              targetWeight: 60.0,
              targetReps: 10,
            ),
          ),
          lastSessionMeta: 'last: 55×10',
        ),
        Exercise(
          id: 'b-curl',
          name: 'Leg curl',
          role: ExerciseRole.hyp,
          meta: '3×12 · 40 kg',
          restTargetSeconds: 120,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'b-curl-$i',
              setNumber: i + 1,
              targetWeight: 40.0,
              targetReps: 12,
            ),
          ),
        ),
        Exercise(
          id: 'b-rot',
          name: 'Landmine rotation',
          role: ExerciseRole.rot,
          meta: '3×8/side · 15 kg',
          restTargetSeconds: 90,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'b-rot-$i',
              setNumber: i + 1,
              targetWeight: 15.0,
              targetReps: 8,
            ),
          ),
        ),
      ],
    );
  }

  static Workout _createWorkoutC() {
    return Workout(
      id: 'workout-c',
      key: 'C',
      title: 'Workout C',
      subtitle: 'Full Body 3×',
      estimatedMinutes: 60,
      exercises: [
        Exercise(
          id: 'c-rdl',
          name: 'Romanian deadlift',
          role: ExerciseRole.str,
          meta: '3×8 · 90 kg',
          restTargetSeconds: 150,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'c-rdl-$i',
              setNumber: i + 1,
              targetWeight: 90.0,
              targetReps: 8,
            ),
          ),
        ),
        Exercise(
          id: 'c-inc',
          name: 'Incline DB press',
          role: ExerciseRole.hyp,
          meta: '3×10 · 26 kg',
          restTargetSeconds: 120,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'c-inc-$i',
              setNumber: i + 1,
              targetWeight: 26.0,
              targetReps: 10,
            ),
          ),
        ),
        Exercise(
          id: 'c-row',
          name: 'Single-arm DB row',
          role: ExerciseRole.hyp,
          meta: '3×10/arm · 28 kg',
          restTargetSeconds: 120,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'c-row-$i',
              setNumber: i + 1,
              targetWeight: 28.0,
              targetReps: 10,
            ),
          ),
        ),
        Exercise(
          id: 'c-lp',
          name: 'Leg press',
          role: ExerciseRole.hyp,
          meta: '3×12 · 140 kg',
          restTargetSeconds: 120,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'c-lp-$i',
              setNumber: i + 1,
              targetWeight: 140.0,
              targetReps: 12,
            ),
          ),
        ),
        Exercise(
          id: 'c-pal',
          name: 'Pallof press',
          role: ExerciseRole.rot,
          meta: '3×10/side · 12 kg',
          restTargetSeconds: 90,
          sets: List.generate(
            3,
            (i) => WorkoutSet(
              id: 'c-pal-$i',
              setNumber: i + 1,
              targetWeight: 12.0,
              targetReps: 10,
            ),
          ),
        ),
      ],
    );
  }
}
