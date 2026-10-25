import { z } from 'zod';
import type { Scope } from './models.js';

// Stored documents mirror the Flutter `toJson()` shapes in
// lib/domain/models/models.dart. Fields the app requires are validated; unknown
// extra fields pass through so the app can evolve without a Worker deploy.

const shortText = z.string().max(200);
const longText = z.string().max(2000);

const isoDate = z.string().refine((s) => !Number.isNaN(Date.parse(s)), 'must be an ISO 8601 date');

export const ExerciseRoleSchema = z.enum(['str', 'hyp', 'rot', 'wu']);
export type ExerciseRole = z.infer<typeof ExerciseRoleSchema>;

export const WeightUnitSchema = z.enum(['kg', 'lb']);
export type WeightUnit = z.infer<typeof WeightUnitSchema>;

export const WorkoutSetSchema = z.looseObject({
  id: z.string().min(1).max(200),
  setNumber: z.number().int(),
  targetWeight: z.number(),
  targetReps: z.number().int(),
  unit: WeightUnitSchema.optional(),
  isCompleted: z.boolean().optional(),
  actualWeight: z.number().nullish(),
  actualReps: z.number().int().nullish(),
});
export type WorkoutSet = z.infer<typeof WorkoutSetSchema>;

export const ExerciseSchema = z.looseObject({
  id: z.string().min(1).max(200),
  name: shortText,
  role: ExerciseRoleSchema,
  meta: longText,
  restTargetSeconds: z.number().int().optional(),
  sets: z.array(WorkoutSetSchema).max(20),
  changedByAi: z.boolean().optional(),
  aiChangeDescription: longText.nullish(),
  lastSessionMeta: longText.nullish(),
  weeksInPlan: z.number().int().optional(),
  canProgress: z.boolean().optional(),
  variations: z.array(shortText).max(20).optional(),
});
export type Exercise = z.infer<typeof ExerciseSchema>;

export const WorkoutSchema = z.looseObject({
  id: z.string().min(1).max(200),
  key: z.string().min(1).max(200),
  title: shortText,
  subtitle: longText.optional(),
  estimatedMinutes: z.number().int().optional(),
  exercises: z.array(ExerciseSchema).max(30),
});
export type Workout = z.infer<typeof WorkoutSchema>;

export const PlanSchema = z.looseObject({
  id: z.string().min(1).max(200),
  name: shortText,
  sourceCitation: longText,
  whyFullBody: longText,
  currentWeek: z.number().int().optional(),
  totalWeeks: z.number().int().optional(),
  workouts: z.array(WorkoutSchema).max(14),
});
export type Plan = z.infer<typeof PlanSchema>;

export const CompletedSetLogSchema = z.looseObject({
  setId: shortText,
  exerciseId: shortText,
  exerciseName: shortText,
  setNumber: z.number().int(),
  weight: z.number(),
  reps: z.number().int(),
  unit: WeightUnitSchema.optional(),
  completedAt: isoDate,
});
export type CompletedSetLog = z.infer<typeof CompletedSetLogSchema>;

export const WorkoutSessionLogSchema = z.looseObject({
  id: z.string().min(1).max(200),
  workoutKey: shortText,
  workoutTitle: shortText,
  startTime: isoDate,
  endTime: isoDate,
  durationSeconds: z.number().int(),
  totalVolumeKg: z.number(),
  totalSets: z.number().int(),
  completedSets: z.array(CompletedSetLogSchema).max(300),
});
export type WorkoutSessionLog = z.infer<typeof WorkoutSessionLogSchema>;

// App API request bodies (§4.3).

export const ScopesSchema = z
  .array(z.enum(['read', 'write']))
  .min(1)
  .refine((s) => s.includes('read'), "scopes must be ['read'] or ['read', 'write']")
  .transform((s): Scope[] => (s.includes('write') ? ['read', 'write'] : ['read']));

export const PutPlanBodySchema = z.object({
  plan: PlanSchema,
  baseVersion: z.number().int().min(0),
});

export const CreateTokenBodySchema = z.object({
  clientName: z.string().trim().min(1).max(60),
  scopes: ScopesSchema,
});

export const PatchTokenBodySchema = z.object({
  scopes: ScopesSchema,
});

// MCP tool inputs (§4.4). Strict: unknown keys are rejected so a typo surfaces
// as an error instead of a silently ignored field.

const exerciseName = z.string().trim().min(1).max(80);
const setCount = z.number().int().min(1).max(20);
const repCount = z.number().int().min(1).max(100);
const weight = z.number().min(0).max(2000);
const restSeconds = z.number().int().min(0).max(900);
const rationale = z
  .string()
  .trim()
  .min(1)
  .max(1000)
  .describe('Why you are making this change, in one or two sentences. Shown to the user next to the edit.');
const workoutKey = z
  .string()
  .trim()
  .min(1)
  .max(8)
  .describe('Workout key from get_plan, e.g. "A", "B" or "C" (case-insensitive).');
const exerciseId = z
  .string()
  .min(1)
  .max(200)
  .describe('Exercise id from get_plan (workouts[].exercises[].id), e.g. "a-sq" or a UUID. Not the exercise name.');

export const NewExerciseSchema = z.strictObject({
  name: exerciseName.describe('Exercise name as the user would say it, e.g. "Back squat".'),
  role: ExerciseRoleSchema.describe(
    'str = heavy strength lift (3-5 reps), hyp = hypertrophy/volume, rot = rotation/core, wu = warm-up.',
  ),
  sets: setCount.describe('Number of working sets.'),
  reps: repCount.describe('Target reps per set.'),
  weight: weight
    .optional()
    .describe("Target load per set in the plan's unit (see sets[].unit in get_plan, usually kg). 0 or omitted for bodyweight."),
  restTargetSeconds: restSeconds
    .optional()
    .describe('Rest between sets in seconds. Defaults by role: str 180, hyp 120, rot 90, wu 60.'),
});
export type NewExercise = z.infer<typeof NewExerciseSchema>;

export const ExerciseChangesSchema = z
  .strictObject({
    name: exerciseName.optional().describe('New display name.'),
    role: ExerciseRoleSchema.optional(),
    sets: setCount.optional().describe('New number of working sets.'),
    reps: repCount.optional().describe('New target reps for every set.'),
    weight: weight.optional().describe("New target load for every set, in the plan's unit."),
    restTargetSeconds: restSeconds.optional().describe('New rest between sets, in seconds.'),
  })
  .refine((c) => Object.values(c).some((v) => v !== undefined), 'changes must include at least one field');
export type ExerciseChanges = z.infer<typeof ExerciseChangesSchema>;

export const GetHistoryInput = {
  limit: z.number().int().min(1).max(100).optional().describe('Max sessions to return, newest first. Default 20, max 100.'),
  exerciseName: z
    .string()
    .trim()
    .min(1)
    .max(80)
    .optional()
    .describe('Only include sets whose exercise name contains this text (case-insensitive), e.g. "squat".'),
};

export const UpdateExerciseInput = {
  workoutKey,
  exerciseId,
  changes: ExerciseChangesSchema.describe(
    'Fields to change. sets/reps/weight rewrite every set of the exercise (uniform prescription); omitted ones keep their current value.',
  ),
  rationale,
};

export const AddExerciseInput = {
  workoutKey,
  exercise: NewExerciseSchema,
  position: z
    .number()
    .int()
    .min(0)
    .optional()
    .describe('0-based index in the workout to insert at (0 = first). Omit to append at the end.'),
  rationale,
};

export const RemoveExerciseInput = { workoutKey, exerciseId, rationale };

export const SwapExerciseInput = {
  workoutKey,
  exerciseId,
  newName: exerciseName.describe('Name of the replacement exercise, e.g. "Close-grip bench press". Sets, reps and load are kept.'),
  rationale,
};

export const NewPlanSchema = z.strictObject({
  name: z.string().trim().min(1).max(80).describe('Plan name, e.g. "Upper/Lower 4×".'),
  sourceCitation: z
    .string()
    .trim()
    .min(1)
    .max(300)
    .describe('Where the programming comes from, e.g. a book, coach or "Custom by Claude".'),
  totalWeeks: z.number().int().min(1).max(52).describe('Length of the training block in weeks.'),
  workouts: z
    .array(
      z.strictObject({
        key: z.string().trim().min(1).max(8).describe('Short unique key, e.g. "A".'),
        title: z.string().trim().min(1).max(80).describe('e.g. "Workout A" or "Upper 1".'),
        exercises: z.array(NewExerciseSchema).min(1).max(20).describe('In the order they are performed.'),
      }),
    )
    .min(1)
    .max(7)
    .refine(
      (ws) => new Set(ws.map((w) => w.key.toUpperCase())).size === ws.length,
      'workout keys must be unique',
    ),
});
export type NewPlan = z.infer<typeof NewPlanSchema>;

export const CreatePlanInput = { plan: NewPlanSchema, rationale };

// ---- billing, held edits and account recovery ----

export const ReceiptBodySchema = z.strictObject({
  platform: z.enum(['ios', 'android']),
  productId: z.string().trim().min(1).max(200),
  /** iOS: base64 app receipt. Android: the subscription purchase token. */
  receipt: z.string().min(1).max(100_000),
});
export type ReceiptBody = z.infer<typeof ReceiptBodySchema>;

export const RecoverBodySchema = z.strictObject({
  code: z.string().trim().min(1).max(200),
});
