import { describe, expect, it } from 'vitest';
import {
  addExercise,
  buildPlan,
  formatRest,
  metaFor,
  planUnit,
  removeExercise,
  swapExercise,
  toTemplate,
  updateExercise,
} from '../src/plan';
import type { PlanEdit } from '../src/plan';
import { PlanSchema } from '../src/schemas';
import { samplePlan } from './helpers';

function expectOk<T>(edit: PlanEdit<T>) {
  if (!edit.ok) throw new Error(edit.error);
  return edit;
}

describe('formatting', () => {
  it('matches the app meta strings', () => {
    expect(metaFor(4, 4, 100, 'kg')).toBe('4×4 · 100 kg');
    expect(metaFor(3, 10, 22.5, 'lb')).toBe('3×10 · 22.5 lb');
    expect(metaFor(3, 10, 0, 'kg')).toBe('3×10');
    expect(formatRest(180)).toBe('3:00');
    expect(formatRest(75)).toBe('1:15');
  });

  it('planUnit reads the first set unit, defaulting to kg', () => {
    const plan = samplePlan();
    expect(planUnit(plan)).toBe('kg');
    plan.workouts[0].exercises[0].sets[0].unit = 'lb';
    expect(planUnit(plan)).toBe('lb');
    expect(planUnit(null)).toBe('kg');
  });
});

describe('updateExercise', () => {
  it('does not mutate its input', () => {
    const plan = samplePlan();
    const before = JSON.stringify(plan);
    expectOk(updateExercise(plan, 'A', 'a-sq', { reps: 3 }, 'r'));
    expect(JSON.stringify(plan)).toBe(before);
  });

  it.each([
    [{ reps: 3 }, 'Back squat 4×4 → 4×3'],
    [{ sets: 5 }, 'Back squat 4×4 → 5×4'],
    [{ weight: 95 }, 'Back squat 100 → 95 kg'],
    [{ weight: 0 }, 'Back squat 100 kg → bodyweight'],
    [{ sets: 3, weight: 90 }, 'Back squat 4×4 @ 100 kg → 3×4 @ 90 kg'],
    [{ restTargetSeconds: 240 }, 'Back squat rest 3:00 → 4:00'],
    [{ role: 'hyp' as const }, 'Back squat STR → HYP'],
    [{ name: 'Front squat' }, 'Back squat → Front squat'],
    [{ name: 'Front squat', reps: 3 }, 'Back squat → Front squat, 4×4 → 4×3'],
  ])('summarises %j as %s', (changes, summary) => {
    expect(expectOk(updateExercise(samplePlan(), 'A', 'a-sq', changes, 'r')).summary).toBe(summary);
  });

  it('refuses a no-op change', () => {
    const edit = updateExercise(samplePlan(), 'A', 'a-sq', { reps: 4, weight: 100 }, 'r');
    expect(edit).toEqual({ ok: false, error: expect.stringContaining('Nothing to change') });
  });

  it('keeps meta untouched when only name, role or rest change', () => {
    const plan = samplePlan();
    plan.workouts[0].exercises[0].meta = '4×4/leg · 100 kg';
    const edit = expectOk(updateExercise(plan, 'A', 'a-sq', { name: 'Box squat' }, 'r'));
    expect(edit.result.meta).toBe('4×4/leg · 100 kg');
  });
});

describe('add / remove / swap', () => {
  it('addExercise clamps the position and keeps the plan valid', () => {
    const edit = expectOk(addExercise(samplePlan(), 'B', { name: 'Plank', role: 'rot', sets: 3, reps: 1 }, 99, 'core'));
    expect(edit.plan.workouts[1].exercises.at(-1)?.name).toBe('Plank');
    expect(edit.result.restTargetSeconds).toBe(90);
    expect(PlanSchema.safeParse(edit.plan).success).toBe(true);
  });

  it('removeExercise reports the removed exercise', () => {
    const edit = expectOk(removeExercise(samplePlan(), 'A', 'a-bp'));
    expect(edit.result.name).toBe('Bench press');
    expect(edit.plan.workouts[0].exercises).toHaveLength(1);
  });

  it('swapExercise passes the old weeks in plan to the guardrails', () => {
    const edit = expectOk(swapExercise(samplePlan(), 'B', 'b-curl', 'Hammer curl', 'elbows'));
    expect(edit.result.weeksInPlan).toBe(4);
    expect(edit.result.exercise.weeksInPlan).toBe(1);
    expect(swapExercise(samplePlan(), 'B', 'b-curl', 'bicep curl', 'x').ok).toBe(false);
  });
});

describe('buildPlan', () => {
  it('builds a plan the app can parse', () => {
    const { plan } = buildPlan(
      {
        name: 'Travel',
        sourceCitation: 'Custom',
        totalWeeks: 4,
        workouts: [{ key: 'A', title: 'Hotel A', exercises: [{ name: 'Push-up', role: 'hyp', sets: 3, reps: 15 }] }],
      },
      'Dumbbells only',
      'lb',
    );
    expect(PlanSchema.safeParse(plan).success).toBe(true);
    expect(plan.workouts[0].exercises[0].sets[0].unit).toBe('lb');
    expect(plan.workouts[0].estimatedMinutes).toBeGreaterThanOrEqual(15);
  });
});

describe('toTemplate', () => {
  it('clears logged-set state only', () => {
    const plan = samplePlan();
    plan.workouts[0].exercises[0].sets[0] = { ...plan.workouts[0].exercises[0].sets[0], isCompleted: true, actualReps: 5 };
    const t = toTemplate(plan);
    expect(t.workouts[0].exercises[0].sets[0]).toMatchObject({ isCompleted: false, actualReps: null, targetReps: 4 });
    expect(t.futureField).toEqual({ kept: true });
  });
});
