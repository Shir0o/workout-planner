// MCP server (docs/spec/MVP.md §4.4): stateless Streamable HTTP, one server
// instance per request, authenticated by a per-AI token.

import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { WebStandardStreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import type { jsonSchemaValidator } from '@modelcontextprotocol/sdk/validation/types.js';
import { authenticateAiToken } from './auth.js';
import * as db from './db.js';
import { GalpinGuardrails } from './guardrails.js';
import { HttpError, bearerToken } from './http.js';
import type { AiTokenContext, Env } from './models.js';
import * as edits from './plan.js';
import {
  AddExerciseInput,
  CreatePlanInput,
  GetHistoryInput,
  PlanSchema,
  RemoveExerciseInput,
  SwapExerciseInput,
  UpdateExerciseInput,
  type Plan,
} from './schemas.js';

const SERVER_INFO = { name: 'workout-planner', version: '1.0.0' };

const INSTRUCTIONS = `Workout Planner holds the user's strength-training plan and their logged workouts.
- Call get_plan first: edit tools take a workoutKey (e.g. "A") and an exerciseId (e.g. "a-sq") from it, never exercise names.
- Weights are in the unit on each set (sets[].unit, usually kg). Rest is in seconds.
- Every edit shows up in the user's app immediately with your rationale and an Undo button.
- Use get_history to see what the user actually lifted before changing loads.`;

const READ_ONLY_ERROR = (client: string) =>
  `This connection ("${client}") is read-only. Ask the user to allow plan edits for ${client} in the Workout Planner app (Settings → Connect AI).`;

const NO_PLAN_ERROR =
  'The user has no plan on the server yet. Ask them to open the Workout Planner app once so it syncs their plan, or call create_plan to build a new one.';

// Tool inputs are validated with zod by McpServer; the SDK's default Ajv
// validator (only used for elicitation) is never needed, so skip building it.
const noJsonSchemaValidator: jsonSchemaValidator = {
  getValidator() {
    throw new Error('JSON Schema validation is not supported by this server');
  },
};

const ok = (value: unknown): CallToolResult => ({ content: [{ type: 'text', text: JSON.stringify(value) }] });
const fail = (message: string): CallToolResult => ({ isError: true, content: [{ type: 'text', text: message }] });

export async function handleMcp(request: Request, env: Env, pathToken: string | null): Promise<Response> {
  const auth = await authenticateAiToken(pathToken ?? bearerToken(request), env.DB);
  if (request.method !== 'POST') {
    throw new HttpError(405, 'This MCP server is stateless: send JSON-RPC messages with POST', {}, { Allow: 'POST' });
  }
  const server = createMcpServer(env, auth);
  const transport = new WebStandardStreamableHTTPServerTransport({
    sessionIdGenerator: undefined,
    enableJsonResponse: true,
  });
  await server.connect(transport);
  try {
    return await transport.handleRequest(withMcpAccept(request));
  } finally {
    await server.close();
  }
}

/** The transport insists on `Accept: application/json, text/event-stream`; tolerate clients that omit it. */
function withMcpAccept(request: Request): Request {
  const accept = request.headers.get('Accept') ?? '';
  if (accept.includes('application/json') && accept.includes('text/event-stream')) return request;
  const headers = new Headers(request.headers);
  headers.set('Accept', 'application/json, text/event-stream');
  return new Request(request, { headers });
}

export function createMcpServer(env: Env, auth: AiTokenContext): McpServer {
  const server = new McpServer(SERVER_INFO, {
    capabilities: { tools: {} },
    instructions: INSTRUCTIONS,
    jsonSchemaValidator: noJsonSchemaValidator,
  });
  const canRead = auth.scopes.includes('read');

  server.registerTool(
    'get_plan',
    {
      title: 'Get plan',
      description: `Returns {version, plan} for the user's active training plan (plan is null if none is synced yet).
Plan shape: {name, sourceCitation, currentWeek, totalWeeks, workouts: [{key, title, exercises: [{id, name, role, restTargetSeconds, meta, weeksInPlan, sets: [{id, setNumber, targetWeight, targetReps, unit}]}]}]}.
role: str = heavy strength (3-5 reps), hyp = hypertrophy/volume, rot = rotation/core, wu = warm-up. meta is the display summary, e.g. "4×4 · 100 kg".
Call this before any edit to get workoutKey and exerciseId values.`,
      annotations: { readOnlyHint: true, openWorldHint: false },
    },
    async () => {
      if (!canRead) return fail('This token cannot read the plan.');
      return ok(await db.getPlan(env.DB, auth.userId));
    },
  );

  server.registerTool(
    'get_history',
    {
      title: 'Get workout history',
      description: `Returns logged workout sessions, newest first: {sessions: [{id, workoutKey, workoutTitle, startTime, endTime, durationSeconds, totalVolumeKg, totalSets, sets: [{exerciseId, exerciseName, setNumber, weight, reps, unit, completedAt, e1rm?}]}]}.
Sets of 5 reps or fewer include e1rm, the Epley estimated one-rep max w × (1 + reps/30), rounded to 0.1. Use exerciseName to focus on one lift.`,
      inputSchema: GetHistoryInput,
      annotations: { readOnlyHint: true, openWorldHint: false },
    },
    async ({ limit, exerciseName }) => {
      if (!canRead) return fail('This token cannot read history.');
      return ok({ sessions: await history(env, auth.userId, limit ?? 20, exerciseName) });
    },
  );

  server.registerTool(
    'update_exercise',
    {
      title: 'Update exercise',
      description: `Changes one exercise in place: name, role, sets, reps, weight (plan unit, usually kg) and/or restTargetSeconds.
sets/reps/weight rewrite every set with one uniform prescription; omitted ones keep their current value (e.g. changes {reps: 3} turns 4×4 @ 100 kg into 4×3 @ 100 kg).
Requires write access. The edit appears in the user's app with your rationale and an Undo button.`,
      inputSchema: UpdateExerciseInput,
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
    },
    async ({ workoutKey, exerciseId, changes, rationale }) =>
      applyEdit(env, auth, rationale, (plan) => edits.updateExercise(plan, workoutKey, exerciseId, changes, rationale),
        (exercise) => ({ exercise })),
  );

  server.registerTool(
    'add_exercise',
    {
      title: 'Add exercise',
      description: `Adds a new exercise to one workout with a uniform prescription (sets × reps @ weight in the plan unit). A new exercise id is generated and returned.
Requires write access. The edit appears in the user's app with your rationale and an Undo button.`,
      inputSchema: AddExerciseInput,
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
    },
    async ({ workoutKey, exercise, position, rationale }) =>
      applyEdit(env, auth, rationale, (plan) => edits.addExercise(plan, workoutKey, exercise, position, rationale),
        (added) => ({ exercise: added })),
  );

  server.registerTool(
    'remove_exercise',
    {
      title: 'Remove exercise',
      description: `Removes one exercise from a workout. Requires write access. The user can Undo it in the app.`,
      inputSchema: RemoveExerciseInput,
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false },
    },
    async ({ workoutKey, exerciseId, rationale }) =>
      applyEdit(env, auth, rationale, (plan) => edits.removeExercise(plan, workoutKey, exerciseId),
        (removed) => ({ removed: { id: removed.id, name: removed.name } })),
  );

  server.registerTool(
    'swap_exercise',
    {
      title: 'Swap exercise',
      description: `Replaces an exercise with a different movement, keeping its sets, reps, load, rest and position, and restarts its weeks-in-plan count.
Returns non-blocking coaching guardrails (lifts take about 3 weeks to learn, so early swaps should be small variations such as grip or tempo); mention them to the user when relevant.
Requires write access. The edit appears in the user's app with your rationale and an Undo button.`,
      inputSchema: SwapExerciseInput,
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
    },
    async ({ workoutKey, exerciseId, newName, rationale }) =>
      applyEdit(env, auth, rationale, (plan) => edits.swapExercise(plan, workoutKey, exerciseId, newName, rationale),
        ({ exercise, previousName, weeksInPlan }) => ({
          exercise,
          guardrails: GalpinGuardrails.evaluateSwap({
            currentExercise: previousName,
            proposedExercise: exercise.name,
            weekOfBlock: weeksInPlan,
          }),
        })),
  );

  server.registerTool(
    'create_plan',
    {
      title: 'Create plan',
      description: `Replaces the user's entire active plan with a new one, immediately; the previous plan can be restored with Undo in the app.
Use only when the user asks for a new program; use the other edit tools for tweaks. Weights use the unit of the current plan (kg if none).
Requires write access.`,
      inputSchema: CreatePlanInput,
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false },
    },
    async ({ plan: input, rationale }) => {
      if (!auth.scopes.includes('write')) return fail(READ_ONLY_ERROR(auth.clientName));
      for (let attempt = 0; attempt < 3; attempt++) {
        const current = await db.getPlan(env.DB, auth.userId);
        const { plan, summary } = edits.buildPlan(input, rationale, edits.planUnit(current.plan));
        const version = await db.writePlan(env.DB, auth.userId, current.version, PlanSchema.parse(plan), {
          source: 'ai',
          clientName: auth.clientName,
          summary,
          before: current.plan,
          rationale,
        });
        if (version !== null) return ok({ version, summary, plan });
      }
      return fail(CONFLICT_ERROR);
    },
  );

  return server;
}

const CONFLICT_ERROR = 'The plan was changed elsewhere at the same moment. Call get_plan and try again.';

/** Read-modify-write with optimistic concurrency; recomputes the edit if another write wins the race. */
async function applyEdit<T>(
  env: Env,
  auth: AiTokenContext,
  rationale: string,
  edit: (plan: Plan) => edits.PlanEdit<T>,
  present: (result: T) => Record<string, unknown>,
): Promise<CallToolResult> {
  if (!auth.scopes.includes('write')) return fail(READ_ONLY_ERROR(auth.clientName));
  for (let attempt = 0; attempt < 3; attempt++) {
    const { plan, version } = await db.getPlan(env.DB, auth.userId);
    if (!plan) return fail(NO_PLAN_ERROR);
    const result = edit(plan);
    if (!result.ok) return fail(result.error);
    const newVersion = await db.writePlan(env.DB, auth.userId, version, PlanSchema.parse(result.plan), {
      source: 'ai',
      clientName: auth.clientName,
      summary: result.summary,
      before: plan,
      rationale,
    });
    if (newVersion !== null) return ok({ version: newVersion, summary: result.summary, ...present(result.result) });
  }
  return fail(CONFLICT_ERROR);
}

const HISTORY_SCAN_LIMIT = 500;

async function history(env: Env, userId: string, limit: number, exerciseName: string | undefined) {
  const needle = exerciseName?.toLowerCase();
  const logs = await db.listSessions(env.DB, userId, needle ? HISTORY_SCAN_LIMIT : limit);
  const sessions = logs.map((log) => ({
    id: log.id,
    workoutKey: log.workoutKey,
    workoutTitle: log.workoutTitle,
    startTime: log.startTime,
    endTime: log.endTime,
    durationSeconds: log.durationSeconds,
    totalVolumeKg: log.totalVolumeKg,
    totalSets: log.totalSets,
    sets: log.completedSets
      .filter((s) => !needle || s.exerciseName.toLowerCase().includes(needle))
      .map((s) => ({
        exerciseId: s.exerciseId,
        exerciseName: s.exerciseName,
        setNumber: s.setNumber,
        weight: s.weight,
        reps: s.reps,
        unit: s.unit ?? 'kg',
        completedAt: s.completedAt,
        ...(s.reps > 0 && s.reps <= 5 && s.weight > 0
          ? { e1rm: Math.round(GalpinGuardrails.calculateE1RM(s.weight, s.reps) * 10) / 10 }
          : {}),
      })),
  }));
  return (needle ? sessions.filter((s) => s.sets.length > 0) : sessions).slice(0, limit);
}
