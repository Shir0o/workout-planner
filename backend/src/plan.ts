// Pure plan edits used by the MCP write tools. Each returns a new plan plus a
// one-line human summary for the AI change card; the input plan is untouched.

import type {
  Exercise,
  ExerciseChanges,
  ExerciseRole,
  NewExercise,
  NewPlan,
  Plan,
  WeightUnit,
  Workout,
  WorkoutSet,
} from './schemas.js';

export type PlanEdit<T> = { ok: true; plan: Plan; summary: string; result: T } | { ok: false; error: string };

const DEFAULT_REST: Record<ExerciseRole, number> = { str: 180, hyp: 120, rot: 90, wu: 60 };

export function formatWeight(weight: number): string {
  return Number.isInteger(weight) ? String(weight) : String(Math.round(weight * 100) / 100);
}

export function formatRest(seconds: number): string {
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

/** Matches the app's meta strings, e.g. "4×4 · 100 kg". */
export function metaFor(sets: number, reps: number, weight: number, unit: WeightUnit): string {
  return weight > 0 ? `${sets}×${reps} · ${formatWeight(weight)} ${unit}` : `${sets}×${reps}`;
}

export function planUnit(plan: Plan | null): WeightUnit {
  for (const w of plan?.workouts ?? []) {
    for (const e of w.exercises) {
      const unit = e.sets.find((s) => s.unit)?.unit;
      if (unit) return unit;
    }
  }
  return 'kg';
}

/** Uniform sets; keeps the ids of positions that already existed. */
export function buildSets(count: number, reps: number, weight: number, unit: WeightUnit, existing: WorkoutSet[] = []): WorkoutSet[] {
  return Array.from({ length: count }, (_, i) => ({
    id: existing[i]?.id ?? crypto.randomUUID(),
    setNumber: i + 1,
    targetWeight: weight,
    targetReps: reps,
    unit,
    isCompleted: false,
    actualWeight: null,
    actualReps: null,
  }));
}

/** The app pushes plans as templates; drop any logged-set state that slipped through. */
export function toTemplate(plan: Plan): Plan {
  return {
    ...plan,
    workouts: plan.workouts.map((w) => ({
      ...w,
      exercises: w.exercises.map((e) => ({
        ...e,
        sets: e.sets.map((s) => ({ ...s, isCompleted: false, actualWeight: null, actualReps: null })),
      })),
    })),
  };
}

interface Prescription {
  sets: number;
  reps: number;
  weight: number;
  unit: WeightUnit;
}

function prescriptionOf(exercise: Exercise, fallbackUnit: WeightUnit): Prescription {
  const first = exercise.sets[0];
  return {
    sets: exercise.sets.length,
    reps: first?.targetReps ?? 0,
    weight: first?.targetWeight ?? 0,
    unit: first?.unit ?? fallbackUnit,
  };
}

const load = (p: Prescription) => (p.weight > 0 ? `${formatWeight(p.weight)} ${p.unit}` : 'bodyweight');

function describePrescriptionChange(before: Prescription, after: Prescription): string | null {
  const shape = before.sets !== after.sets || before.reps !== after.reps;
  const weight = before.weight !== after.weight;
  if (shape && weight) {
    return `${before.sets}×${before.reps} @ ${load(before)} → ${after.sets}×${after.reps} @ ${load(after)}`;
  }
  if (shape) return `${before.sets}×${before.reps} → ${after.sets}×${after.reps}`;
  if (weight) {
    return before.weight > 0 && after.weight > 0
      ? `${formatWeight(before.weight)} → ${formatWeight(after.weight)} ${after.unit}`
      : `${load(before)} → ${load(after)}`;
  }
  return null;
}

const aiDescription = (summary: string, rationale: string) => `${summary} — ${rationale}`;

function locateWorkout(plan: Plan, key: string): { index: number } | { error: string } {
  const wanted = key.trim().toUpperCase();
  const index = plan.workouts.findIndex((w) => w.key.toUpperCase() === wanted);
  if (index >= 0) return { index };
  const valid = plan.workouts.map((w) => `${w.key} (${w.title})`).join(', ') || 'none';
  return { error: `Unknown workoutKey "${key}". Valid keys: ${valid}.` };
}

function locateExercise(plan: Plan, workout: Workout, exerciseId: string): { index: number } | { error: string } {
  const index = workout.exercises.findIndex((e) => e.id === exerciseId);
  if (index >= 0) return { index };
  const valid = workout.exercises.map((e) => `${e.id} (${e.name})`).join(', ') || 'none';
  let error = `Unknown exerciseId "${exerciseId}" in workout ${workout.key}. Valid ids: ${valid}.`;
  const elsewhere = plan.workouts.find((w) => w.exercises.some((e) => e.id === exerciseId));
  if (elsewhere) error += ` That id belongs to workout ${elsewhere.key}.`;
  return { error };
}

function locate(plan: Plan, workoutKey: string, exerciseId: string) {
  const w = locateWorkout(plan, workoutKey);
  if ('error' in w) return w;
  const e = locateExercise(plan, plan.workouts[w.index], exerciseId);
  if ('error' in e) return e;
  return { workoutIndex: w.index, exerciseIndex: e.index };
}

export function updateExercise(
  plan: Plan,
  workoutKey: string,
  exerciseId: string,
  changes: ExerciseChanges,
  rationale: string,
): PlanEdit<Exercise> {
  const at = locate(plan, workoutKey, exerciseId);
  if ('error' in at) return { ok: false, error: at.error };
  const next = structuredClone(plan);
  const workout = next.workouts[at.workoutIndex];
  const before = workout.exercises[at.exerciseIndex];
  const after: Exercise = { ...before };

  const unit = planUnit(plan);
  const was = prescriptionOf(before, unit);
  const now: Prescription = {
    sets: changes.sets ?? was.sets,
    reps: changes.reps ?? was.reps,
    weight: changes.weight ?? was.weight,
    unit: was.unit,
  };
  const prescriptionText = describePrescriptionChange(was, now);
  if (prescriptionText) {
    after.sets = buildSets(now.sets, now.reps, now.weight, now.unit, before.sets);
    after.meta = metaFor(now.sets, now.reps, now.weight, now.unit);
  }
  if (changes.name !== undefined) after.name = changes.name;
  if (changes.role !== undefined) after.role = changes.role;
  if (changes.restTargetSeconds !== undefined) after.restTargetSeconds = changes.restTargetSeconds;

  const parts: string[] = [];
  if (prescriptionText) parts.push(prescriptionText);
  const restBefore = before.restTargetSeconds ?? DEFAULT_REST[before.role];
  if (after.restTargetSeconds !== undefined && after.restTargetSeconds !== restBefore) {
    parts.push(`rest ${formatRest(restBefore)} → ${formatRest(after.restTargetSeconds)}`);
  }
  if (after.role !== before.role) parts.push(`${before.role.toUpperCase()} → ${after.role.toUpperCase()}`);
  const renamed = after.name !== before.name;
  if (!renamed && parts.length === 0) {
    return { ok: false, error: `Nothing to change: ${before.name} already matches those values.` };
  }
  const subject = renamed ? `${before.name} → ${after.name}` : before.name;
  const summary = parts.length ? `${subject}${renamed ? ', ' : ' '}${parts.join(', ')}` : subject;

  after.changedByAi = true;
  after.aiChangeDescription = aiDescription(summary, rationale);
  workout.exercises[at.exerciseIndex] = after;
  return { ok: true, plan: next, summary, result: after };
}

export function newExercise(input: NewExercise, unit: WeightUnit, description: string): Exercise {
  const weight = input.weight ?? 0;
  return {
    id: crypto.randomUUID(),
    name: input.name,
    role: input.role,
    meta: metaFor(input.sets, input.reps, weight, unit),
    restTargetSeconds: input.restTargetSeconds ?? DEFAULT_REST[input.role],
    sets: buildSets(input.sets, input.reps, weight, unit),
    changedByAi: true,
    aiChangeDescription: description,
    lastSessionMeta: null,
    weeksInPlan: 1,
    canProgress: false,
    variations: [],
  };
}

function describeNew(input: NewExercise, unit: WeightUnit): string {
  const weight = input.weight ?? 0;
  return `${input.name} ${input.sets}×${input.reps}${weight > 0 ? ` @ ${formatWeight(weight)} ${unit}` : ''}`;
}

export function addExercise(
  plan: Plan,
  workoutKey: string,
  input: NewExercise,
  position: number | undefined,
  rationale: string,
): PlanEdit<Exercise> {
  const w = locateWorkout(plan, workoutKey);
  if ('error' in w) return { ok: false, error: w.error };
  const next = structuredClone(plan);
  const workout = next.workouts[w.index];
  const unit = planUnit(plan);
  const summary = `Added ${describeNew(input, unit)} to ${workout.title}`;
  const exercise = newExercise(input, unit, aiDescription(summary, rationale));
  const at = Math.min(position ?? workout.exercises.length, workout.exercises.length);
  workout.exercises.splice(at, 0, exercise);
  return { ok: true, plan: next, summary, result: exercise };
}

export function removeExercise(plan: Plan, workoutKey: string, exerciseId: string): PlanEdit<Exercise> {
  const at = locate(plan, workoutKey, exerciseId);
  if ('error' in at) return { ok: false, error: at.error };
  const next = structuredClone(plan);
  const workout = next.workouts[at.workoutIndex];
  const [removed] = workout.exercises.splice(at.exerciseIndex, 1);
  return { ok: true, plan: next, summary: `Removed ${removed.name} from ${workout.title}`, result: removed };
}

export function swapExercise(
  plan: Plan,
  workoutKey: string,
  exerciseId: string,
  newName: string,
  rationale: string,
): PlanEdit<{ exercise: Exercise; previousName: string; weeksInPlan: number }> {
  const at = locate(plan, workoutKey, exerciseId);
  if ('error' in at) return { ok: false, error: at.error };
  const next = structuredClone(plan);
  const workout = next.workouts[at.workoutIndex];
  const before = workout.exercises[at.exerciseIndex];
  if (before.name.trim().toLowerCase() === newName.trim().toLowerCase()) {
    return { ok: false, error: `Nothing to change: the exercise is already called ${before.name}.` };
  }
  const summary = `Swapped ${before.name} → ${newName} in ${workout.title}`;
  // Same reset as the app's own swap: the new lift starts its learning window.
  const exercise: Exercise = {
    ...before,
    name: newName,
    weeksInPlan: 1,
    canProgress: false,
    lastSessionMeta: null,
    changedByAi: true,
    aiChangeDescription: aiDescription(summary, rationale),
  };
  workout.exercises[at.exerciseIndex] = exercise;
  return {
    ok: true,
    plan: next,
    summary,
    result: { exercise, previousName: before.name, weeksInPlan: before.weeksInPlan ?? plan.currentWeek ?? 1 },
  };
}

function estimateMinutes(exercises: Exercise[]): number {
  const seconds = exercises.reduce((sum, e) => sum + e.sets.length * ((e.restTargetSeconds ?? 120) + 45), 0);
  return Math.max(15, Math.round(seconds / 60 / 5) * 5);
}

/** A fresh plan from create_plan input, in the unit of the plan it replaces. */
export function buildPlan(input: NewPlan, rationale: string, unit: WeightUnit): { plan: Plan; summary: string } {
  const exerciseCount = input.workouts.reduce((n, w) => n + w.exercises.length, 0);
  const summary = `New plan "${input.name}": ${input.workouts.length} workout${input.workouts.length === 1 ? '' : 's'}, ${exerciseCount} exercises`;
  const description = aiDescription(`Part of new plan "${input.name}"`, rationale);
  const plan: Plan = {
    id: crypto.randomUUID(),
    name: input.name,
    sourceCitation: input.sourceCitation,
    whyFullBody: rationale,
    currentWeek: 1,
    totalWeeks: input.totalWeeks,
    workouts: input.workouts.map((w) => {
      const exercises = w.exercises.map((e) => newExercise(e, unit, description));
      return {
        id: crypto.randomUUID(),
        key: w.key,
        title: w.title,
        subtitle: input.name,
        estimatedMinutes: estimateMinutes(exercises),
        exercises,
      };
    }),
  };
  return { plan, summary };
}
