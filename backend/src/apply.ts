// One place that turns an MCP tool call into a stored plan version. Both the
// MCP server and the held-edit replay use it, so a change held on Free applies
// exactly as it would have when the AI asked for it.

import { z } from 'zod';
import * as db from './db.js';
import * as edits from './plan.js';
import {
  AddExerciseInput,
  CreatePlanInput,
  PlanSchema,
  RemoveExerciseInput,
  SwapExerciseInput,
  UpdateExerciseInput,
  type Exercise,
  type Plan,
} from './schemas.js';

export type SwapPreview = { exercise: Exercise; previousName: string; weeksInPlan: number };

export const TOOL_SCHEMAS = {
  update_exercise: z.object(UpdateExerciseInput),
  add_exercise: z.object(AddExerciseInput),
  remove_exercise: z.object(RemoveExerciseInput),
  swap_exercise: z.object(SwapExerciseInput),
  create_plan: z.object(CreatePlanInput),
} as const;

export type ToolName = keyof typeof TOOL_SCHEMAS;
export type ToolInput = z.infer<(typeof TOOL_SCHEMAS)[ToolName]>;

export function isToolName(value: string): value is ToolName {
  return Object.hasOwn(TOOL_SCHEMAS, value);
}

export const NO_PLAN_ERROR =
  'The user has no plan on the server yet. Ask them to open the app once so it syncs their plan, or call create_plan to build a new one.';

export const CONFLICT_ERROR = 'The plan was changed elsewhere at the same moment. Call get_plan and try again.';

export type ApplyResult =
  | { ok: true; version: number; summary: string; result: unknown }
  | { ok: false; error: string };

function editFor(plan: Plan, tool: ToolName, input: ToolInput, rationale: string): edits.PlanEdit<unknown> {
  switch (tool) {
    case 'update_exercise': {
      const i = input as z.infer<typeof TOOL_SCHEMAS.update_exercise>;
      return edits.updateExercise(plan, i.workoutKey, i.exerciseId, i.changes, rationale);
    }
    case 'add_exercise': {
      const i = input as z.infer<typeof TOOL_SCHEMAS.add_exercise>;
      return edits.addExercise(plan, i.workoutKey, i.exercise, i.position, rationale);
    }
    case 'remove_exercise': {
      const i = input as z.infer<typeof TOOL_SCHEMAS.remove_exercise>;
      return edits.removeExercise(plan, i.workoutKey, i.exerciseId);
    }
    case 'swap_exercise': {
      const i = input as z.infer<typeof TOOL_SCHEMAS.swap_exercise>;
      return edits.swapExercise(plan, i.workoutKey, i.exerciseId, i.newName, rationale);
    }
    case 'create_plan':
      throw new Error('create_plan replaces the plan and is handled separately');
  }
}

const ATTEMPTS = 3;

/** One-line description of what a held edit would do, for the app card. */
export function previewToolEdit(plan: Plan | null, tool: ToolName, input: unknown, rationale: string): string {
  const parsed = TOOL_SCHEMAS[tool].safeParse(input);
  if (!parsed.success) return 'AI edit (could not preview)';
  if (tool === 'create_plan') {
    const { plan: newPlan } = parsed.data as z.infer<typeof TOOL_SCHEMAS.create_plan>;
    return `New plan "${newPlan.name}"`;
  }
  if (!plan) return 'AI edit (no plan on the server yet)';
  const edit = editFor(plan, tool, parsed.data, rationale);
  return edit.ok ? edit.summary : 'AI edit (could not preview)';
}

export async function applyToolEdit(
  d1: D1Database,
  args: { userId: string; clientName: string; tool: ToolName; input: unknown; rationale: string },
): Promise<ApplyResult> {
  const parsed = TOOL_SCHEMAS[args.tool].safeParse(args.input);
  if (!parsed.success) {
    return { ok: false, error: parsed.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('; ') };
  }

  if (args.tool === 'create_plan') {
    const { plan: newPlan, rationale } = parsed.data as z.infer<typeof TOOL_SCHEMAS.create_plan>;
    for (let attempt = 0; attempt < ATTEMPTS; attempt++) {
      const current = await db.getPlan(d1, args.userId);
      const { plan, summary } = edits.buildPlan(newPlan, rationale, edits.planUnit(current.plan));
      const version = await db.writePlan(d1, args.userId, current.version, PlanSchema.parse(plan), {
        source: 'ai',
        clientName: args.clientName,
        summary,
        before: current.plan,
        rationale,
      });
      if (version !== null) return { ok: true, version, summary, result: plan };
    }
    return { ok: false, error: CONFLICT_ERROR };
  }

  for (let attempt = 0; attempt < ATTEMPTS; attempt++) {
    const current = await db.getPlan(d1, args.userId);
    if (!current.plan) return { ok: false, error: NO_PLAN_ERROR };
    const edit = editFor(current.plan, args.tool, parsed.data, args.rationale);
    if (!edit.ok) return { ok: false, error: edit.error };
    const version = await db.writePlan(d1, args.userId, current.version, PlanSchema.parse(edit.plan), {
      source: 'ai',
      clientName: args.clientName,
      summary: edit.summary,
      before: current.plan,
      rationale: args.rationale,
    });
    if (version !== null) return { ok: true, version, summary: edit.summary, result: edit.result };
  }
  return { ok: false, error: CONFLICT_ERROR };
}
