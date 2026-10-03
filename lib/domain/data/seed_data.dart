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

  static Plan createBlankPlan() {
    return const Plan(
      id: 'blank-plan',
      name: 'My Plan',
      sourceCitation: 'Custom Plan',
      whyFullBody: 'Custom routine',
      currentWeek: 1,
      totalWeeks: 12,
      workouts: [
        Workout(
          id: 'workout-a',
          key: 'A',
          title: 'Workout A',
          subtitle: 'Custom',
          estimatedMinutes: 45,
          exercises: [],
        ),
      ],
    );
  }

  static List<Plan> createSeedOtherPlans() {
    return const [
      Plan(
        id: 'upper-lower-4x',
        name: 'Upper/Lower 4×',
        sourceCitation: 'by Claude · 28 Sep · not started',
        whyFullBody: 'Upper and lower body split across 4 sessions',
        currentWeek: 1,
        totalWeeks: 12,
        workouts: [],
      ),
      Plan(
        id: 'hotel-gym',
        name: 'Hotel gym',
        sourceCitation: 'by you · 2 workouts',
        whyFullBody: 'Dumbbell and bodyweight travel routine',
        currentWeek: 1,
        totalWeeks: 12,
        workouts: [],
      ),
    ];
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
          weeksInPlan: 2,
          canProgress: true,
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
          weeksInPlan: 2,
          variations: const [
            'Close grip',
            'Paused reps',
            '15° incline',
            'Dumbbells',
            'Swiss bar',
          ],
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

  static List<ConnectedAi> createSeedConnectedAis() {
    return [
      const ConnectedAi(
        id: 'claude',
        name: 'Claude',
        lastUsed: '2 min ago',
        canRead: true,
        canWrite: true,
      ),
      const ConnectedAi(
        id: 'chatgpt',
        name: 'ChatGPT',
        lastUsed: '5 days ago',
        canRead: true,
        canWrite: false,
      ),
    ];
  }

  static List<PastSession> createSeedPastSessions() {
    // September 2026 sessions (matching Turn 6b: 12 sessions on days 3, 5, 8, 10, 12, 15, 17, 19, 22, 24, 28)
    return [
      _createPastSession(
        id: 'sep-03',
        year: 2026,
        month: 9,
        day: 3,
        workoutKey: 'A',
        workoutTitle: 'Workout A',
        durationMinutes: 52,
        timeRange: '07:15–08:07',
        totalSets: 16,
        totalVolumeKg: 7950,
      ),
      _createPastSession(
        id: 'sep-05',
        year: 2026,
        month: 9,
        day: 5,
        workoutKey: 'B',
        workoutTitle: 'Workout B',
        durationMinutes: 55,
        timeRange: '08:00–08:55',
        totalSets: 17,
        totalVolumeKg: 7600,
      ),
      _createPastSession(
        id: 'sep-08',
        year: 2026,
        month: 9,
        day: 8,
        workoutKey: 'C',
        workoutTitle: 'Workout C',
        durationMinutes: 50,
        timeRange: '07:30–08:20',
        totalSets: 15,
        totalVolumeKg: 6800,
      ),
      _createPastSession(
        id: 'sep-10',
        year: 2026,
        month: 9,
        day: 10,
        workoutKey: 'A',
        workoutTitle: 'Workout A',
        durationMinutes: 56,
        timeRange: '07:10–08:06',
        totalSets: 16,
        totalVolumeKg: 8000,
      ),
      _createPastSession(
        id: 'sep-12',
        year: 2026,
        month: 9,
        day: 12,
        workoutKey: 'B',
        workoutTitle: 'Workout B',
        durationMinutes: 58,
        timeRange: '09:00–09:58',
        totalSets: 17,
        totalVolumeKg: 7750,
      ),
      _createPastSession(
        id: 'sep-15',
        year: 2026,
        month: 9,
        day: 15,
        workoutKey: 'C',
        workoutTitle: 'Workout C',
        durationMinutes: 48,
        timeRange: '07:20–08:08',
        totalSets: 15,
        totalVolumeKg: 6900,
      ),
      _createPastSession(
        id: 'sep-17',
        year: 2026,
        month: 9,
        day: 17,
        workoutKey: 'A',
        workoutTitle: 'Workout A',
        durationMinutes: 53,
        timeRange: '07:14–08:07',
        totalSets: 16,
        totalVolumeKg: 8050,
      ),
      _createPastSession(
        id: 'sep-19',
        year: 2026,
        month: 9,
        day: 19,
        workoutKey: 'B',
        workoutTitle: 'Workout B',
        durationMinutes: 54,
        timeRange: '08:30–09:24',
        totalSets: 17,
        totalVolumeKg: 7800,
      ),
      _createPastSession(
        id: 'sep-22',
        year: 2026,
        month: 9,
        day: 22,
        workoutKey: 'C',
        workoutTitle: 'Workout C',
        durationMinutes: 51,
        timeRange: '07:25–08:16',
        totalSets: 15,
        totalVolumeKg: 7000,
      ),
      // Turn 6c target session: Thu 24 Sep · Workout A · 54 min · 16 sets · 8,120 kg · 1 PR
      PastSession(
        id: 'sep-24',
        date: DateTime(2026, 9, 24),
        workoutKey: 'A',
        workoutTitle: 'Workout A',
        durationMinutes: 54,
        timeRange: '07:12–08:06',
        totalSets: 16,
        totalVolumeKg: 8120,
        prCount: 1,
        exercises: [
          const LoggedExercise(
            id: 'log-sq',
            name: 'Back squat',
            prBadge: 'PR 118',
            sets: [
              LoggedSet(id: 's1', weight: 100, reps: 5),
              LoggedSet(id: 's2', weight: 100, reps: 5),
              LoggedSet(id: 's3', weight: 100, reps: 5),
              LoggedSet(id: 's4', weight: 100, reps: 4),
            ],
          ),
          const LoggedExercise(
            id: 'log-bp',
            name: 'Bench press',
            sets: [
              LoggedSet(id: 'b1', weight: 75, reps: 5),
              LoggedSet(id: 'b2', weight: 75, reps: 5),
              LoggedSet(id: 'b3', weight: 75, reps: 5),
              LoggedSet(id: 'b4', weight: 75, reps: 5),
            ],
          ),
          const LoggedExercise(
            id: 'log-row',
            name: 'Chest-supported row',
            sets: [
              LoggedSet(id: 'r1', weight: 30, reps: 10),
              LoggedSet(id: 'r2', weight: 30, reps: 10),
              LoggedSet(id: 'r3', weight: 30, reps: 9),
            ],
          ),
          const LoggedExercise(
            id: 'log-wl',
            name: 'Walking lunge',
            sets: [
              LoggedSet(id: 'w1', weight: 20, reps: 12),
              LoggedSet(id: 'w2', weight: 20, reps: 12),
              LoggedSet(id: 'w3', weight: 20, reps: 12),
            ],
          ),
          const LoggedExercise(
            id: 'log-pal',
            name: 'Pallof press',
            sets: [
              LoggedSet(
                id: 'p1',
                weight: 10,
                reps: 10,
                customRepsLabel: '10/side',
              ),
              LoggedSet(
                id: 'p2',
                weight: 10,
                reps: 10,
                customRepsLabel: '10/side',
              ),
            ],
          ),
        ],
      ),
      _createPastSession(
        id: 'sep-28',
        year: 2026,
        month: 9,
        day: 28,
        workoutKey: 'B',
        workoutTitle: 'Workout B',
        durationMinutes: 57,
        timeRange: '08:10–09:07',
        totalSets: 17,
        totalVolumeKg: 7850,
      ),
    ];
  }

  static PastSession _createPastSession({
    required String id,
    required int year,
    required int month,
    required int day,
    required String workoutKey,
    required String workoutTitle,
    required int durationMinutes,
    required String timeRange,
    required int totalSets,
    required double totalVolumeKg,
    int prCount = 0,
  }) {
    return PastSession(
      id: id,
      date: DateTime(year, month, day),
      workoutKey: workoutKey,
      workoutTitle: workoutTitle,
      durationMinutes: durationMinutes,
      timeRange: timeRange,
      totalSets: totalSets,
      totalVolumeKg: totalVolumeKg,
      prCount: prCount,
      exercises: [
        const LoggedExercise(
          id: 'ex-1',
          name: 'Primary Lift',
          sets: [
            LoggedSet(id: 's1', weight: 100, reps: 4),
            LoggedSet(id: 's2', weight: 100, reps: 4),
            LoggedSet(id: 's3', weight: 100, reps: 4),
            LoggedSet(id: 's4', weight: 100, reps: 4),
          ],
        ),
      ],
    );
  }

  // Turn 8: Seed Coach Clients (from Turn 8a / 8b)
  static List<CoachClient> createSeedCoachClients() {
    return [
      CoachClient(
        id: 'client-maya-ruiz',
        name: 'Maya Ruiz',
        initials: 'MR',
        activePlanName: 'Full Body 3×',
        blockCurrentWeek: 4,
        blockTotalWeeks: 12,
        lastTrainedDate: 'today',
        status: ClientStatus.active,
        blockSessionsDone: 10,
        blockSessionsTotal: 11,
        prsThisWeek: 2,
        recentLogsSummary: const [
          'Today · B · Deadlift 125×4 PR · 14/14',
          'Mon · A · Squat 90×4 PR · 14/14',
          'Fri · C · short on time · 7/15',
          'Wed · B · Press 40×4 · 14/14',
        ],
        changesToReview: [
          const ClientChangeItem(
            id: 'c1',
            workoutKey: 'Workout A · weight',
            changeType: 'weight',
            exerciseName: 'Bench press',
            beforeText: '4×4 · 50 kg',
            afterText: '4×4 · 52.5 kg (+5%)',
            dayLabel: 'Mon',
          ),
          const ClientChangeItem(
            id: 'c2',
            workoutKey: 'Workout A · swap',
            changeType: 'swap',
            exerciseName: 'Bulgarian split squat',
            beforeText: 'Bulgarian split squat',
            afterText: 'Walking lunge 3×10/leg',
            guardrailTip:
                'Swapped in week 4. Galpin suggests keeping lifts 6–12 weeks; a micro-variation (DB, rear foot lower) may be enough.',
            dayLabel: 'Mon',
          ),
        ],
      ),
      const CoachClient(
        id: 'client-jonas-ott',
        name: 'Jonas Ott',
        initials: 'JO',
        activePlanName: 'Upper/Lower',
        blockCurrentWeek: 9,
        blockTotalWeeks: 12,
        lastTrainedDate: '8 days ago',
        status: ClientStatus.active,
        amberFlag: '3 missed',
        blockSessionsDone: 24,
        blockSessionsTotal: 36,
        prsThisWeek: 0,
      ),
      const CoachClient(
        id: 'client-priya-kumar',
        name: 'Priya Kumar',
        initials: 'PK',
        activePlanName: 'Full Body',
        blockCurrentWeek: 6,
        blockTotalWeeks: 12,
        lastTrainedDate: 'yesterday',
        status: ClientStatus.active,
        amberFlag: 'no deload',
        blockSessionsDone: 18,
        blockSessionsTotal: 18,
        prsThisWeek: 1,
      ),
      CoachClient(
        id: 'client-tom-berg',
        name: 'Tom Berg',
        initials: 'TB',
        activePlanName: 'Full Body',
        blockCurrentWeek: 2,
        blockTotalWeeks: 12,
        lastTrainedDate: 'today',
        status: ClientStatus.active,
        blockSessionsDone: 5,
        blockSessionsTotal: 6,
        prsThisWeek: 1,
        changesToReview: const [
          ClientChangeItem(
            id: 'c3',
            workoutKey: 'Workout B · sets',
            changeType: 'sets',
            exerciseName: 'Overhead press',
            beforeText: '3×5 · 45 kg',
            afterText: '4×5 · 45 kg',
            dayLabel: 'Today',
          ),
        ],
      ),
      const CoachClient(
        id: 'client-lena-sato',
        name: 'Lena Sato',
        initials: 'LS',
        activePlanName: 'Strength 4×4',
        blockCurrentWeek: 3,
        blockTotalWeeks: 8,
        lastTrainedDate: '2 days ago',
        status: ClientStatus.active,
        blockSessionsDone: 9,
        blockSessionsTotal: 9,
        prsThisWeek: 2,
      ),
      const CoachClient(
        id: 'client-dev-arora',
        name: 'Dev Arora',
        initials: 'DA',
        activePlanName: 'Full Body 3×',
        blockCurrentWeek: 1,
        blockTotalWeeks: 12,
        lastTrainedDate: 'Invite sent · not joined yet',
        status: ClientStatus.pendingInvite,
        blockSessionsDone: 0,
        blockSessionsTotal: 0,
        prsThisWeek: 0,
      ),
    ];
  }

  // Turn 7i: Seed Held AI Edit
  static HeldAiEdit createSeedHeldAiEdit() {
    return HeldAiEdit(
      id: 'held-ai-edit-1',
      aiName: 'Claude',
      summary:
          'Wants to swap leg curl → Nordic curl and add 1 set of overhead press.',
      details: 'AI edits need Pro. You can make this change by hand.',
      timestamp: DateTime.now().subtract(const Duration(minutes: 15)),
    );
  }
}
