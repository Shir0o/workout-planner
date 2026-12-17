// MCP server (docs/spec/MVP.md §4.4): stateless Streamable HTTP, one server
// instance per request, authenticated as one AI connection: an OAuth access token
// (oauth.ts), a `wp_` token in `Authorization: Bearer`, or the deprecated
// `/mcp/<token>` URL (index.ts).

import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { WebStandardStreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import type { jsonSchemaValidator } from '@modelcontextprotocol/sdk/validation/types.js';
import { applyToolEdit, previewToolEdit, type SwapPreview, type ToolName } from './apply.js';
import * as db from './db.js';
import { resolveEntitlement, type Entitlement } from './entitlements.js';
import { GalpinGuardrails } from './guardrails.js';
import { HttpError } from './http.js';
import { limitMcpToken } from './ratelimit.js';
import type { AiTokenContext, Env } from './models.js';
import {
  AddExerciseInput,
  CreatePlanInput,
  GetHistoryInput,
  RemoveExerciseInput,
  SwapExerciseInput,
  UpdateExerciseInput,
  type Exercise,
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

const PRO_REQUIRED_ERROR =
  'Editing plans needs Forma Pro. The change is saved and will appear in the app; the user can apply it from Today after upgrading, or make it by hand.';

// Tool inputs are validated with zod by McpServer; the SDK's default Ajv
// validator (only used for elicitation) is never needed, so skip building it.
const noJsonSchemaValidator: jsonSchemaValidator = {
  getValidator() {
    throw new Error('JSON Schema validation is not supported by this server');
  },
};

const ok = (value: unknown): CallToolResult => ({ content: [{ type: 'text', text: JSON.stringify(value) }] });
const fail = (message: string): CallToolResult => ({ isError: true, content: [{ type: 'text', text: message }] });

/** Resolves the caller to an AI connection, or throws an HttpError (401/403). */
export type McpAuthenticator = (db: D1Database) => Promise<AiTokenContext>;

/**
 * The per-IP MCP limit (`limitMcpIp`) runs in index.ts for every `/mcp` request,
 * before any token is looked up; this adds the per-connection limit.
 */
export async function handleMcp(request: Request, env: Env, authenticate: McpAuthenticator): Promise<Response> {
  const auth = await authenticate(env.DB);
  await limitMcpToken(auth.tokenId, env);
  if (request.method !== 'POST') {
    throw new HttpError(405, 'This MCP server is stateless: send JSON-RPC messages with POST', {}, { Allow: 'POST' });
  }
  const entitlement = resolveEntitlement(await db.getEntitlementRow(env.DB, auth.userId));
  const server = createMcpServer(env, auth, entitlement);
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

export function createMcpServer(env: Env, auth: AiTokenContext, entitlement: Entitlement): McpServer {
  const server = new McpServer(SERVER_INFO, {
    capabilities: { tools: {} },
    instructions: INSTRUCTIONS,
    jsonSchemaValidator: noJsonSchemaValidator,
  });
  const canRead = auth.scopes.includes('read');

  /**
   * Writes need a write-scoped token and Pro. Without Pro the edit is stored so
   * the user can apply it later (screen 7i); the AI is told what happened.
   */
  const holdUnlessPro = async (tool: ToolName, input: unknown, rationale: string): Promise<CallToolResult | null> => {
    if (!auth.scopes.includes('write')) return fail(READ_ONLY_ERROR(auth.clientName));
    if (entitlement.canWrite) return null;
    const { plan } = await db.getPlan(env.DB, auth.userId);
    await db.insertHeldEdit(env.DB, {
      userId: auth.userId,
      clientName: auth.clientName,
      tool,
      input,
      summary: previewToolEdit(plan, tool, input, rationale),
      rationale,
    });
    return fail(PRO_REQUIRED_ERROR);
  };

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
    async ({ workoutKey, exerciseId, changes, rationale }) => {
      const blocked = await holdUnlessPro(
        'update_exercise',
        { workoutKey, exerciseId, changes, rationale },
        rationale,
      );
      if (blocked) return blocked;
      return runEdit(env, auth, 'update_exercise',
        { workoutKey, exerciseId, changes, rationale },
        rationale,
        (result: Exercise) => ({ exercise: result }));
    },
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
    async ({ workoutKey, exercise, position, rationale }) => {
      const blocked = await holdUnlessPro(
        'add_exercise',
        { workoutKey, exercise, position, rationale },
        rationale,
      );
      if (blocked) return blocked;
      return runEdit(env, auth, 'add_exercise',
        { workoutKey, exercise, position, rationale },
        rationale,
        (added: Exercise) => ({ exercise: added }));
    },
  );

  server.registerTool(
    'remove_exercise',
    {
      title: 'Remove exercise',
      description: `Removes one exercise from a workout. Requires write access. The user can Undo it in the app.`,
      inputSchema: RemoveExerciseInput,
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: false },
    },
    async ({ workoutKey, exerciseId, rationale }) => {
      const blocked = await holdUnlessPro('remove_exercise', { workoutKey, exerciseId, rationale }, rationale);
      if (blocked) return blocked;
      return runEdit(env, auth, 'remove_exercise', { workoutKey, exerciseId, rationale }, rationale,
        (removed: Exercise) => ({ removed: { id: removed.id, name: removed.name } }));
    },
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
    async ({ workoutKey, exerciseId, newName, rationale }) => {
      const blocked = await holdUnlessPro(
        'swap_exercise',
        { workoutKey, exerciseId, newName, rationale },
        rationale,
      );
      if (blocked) return blocked;
      return runEdit(env, auth, 'swap_exercise',
        { workoutKey, exerciseId, newName, rationale },
        rationale,
        ({ exercise, previousName, weeksInPlan }: SwapPreview) => ({
          exercise,
          guardrails: GalpinGuardrails.evaluateSwap({
            currentExercise: previousName,
            proposedExercise: exercise.name,
            weekOfBlock: weeksInPlan,
          }),
        }));
    },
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
      const blocked = await holdUnlessPro('create_plan', { plan: input, rationale }, rationale);
      if (blocked) return blocked;
      return runEdit(env, auth, 'create_plan', { plan: input, rationale }, rationale,
        (plan: Plan) => ({ plan }));
    },
  );

  return server;
}

/** Applies one edit and shapes the tool result; the store is the only writer. */
async function runEdit<T>(
  env: Env,
  auth: AiTokenContext,
  tool: ToolName,
  input: unknown,
  rationale: string,
  present: (result: T) => Record<string, unknown>,
): Promise<CallToolResult> {
  const outcome = await applyToolEdit(env.DB, {
    userId: auth.userId,
    clientName: auth.clientName,
    tool,
    input,
    rationale,
  });
  if (!outcome.ok) return fail(outcome.error);
  return ok({ version: outcome.version, summary: outcome.summary, ...present(outcome.result as T) });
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
