import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import { env } from 'cloudflare:workers';
import worker from '../src/index';
import type { Limiter } from '../src/ratelimit';
import type { Plan, WorkoutSessionLog } from '../src/schemas';

export const BASE = 'https://api.test';

/** Storage bindings only: rate limiters are left out unless a test passes fakes. */
export function testBindings(): Pick<typeof env, 'DB' | 'OAUTH_KV'> {
  return { DB: env.DB, OAUTH_KV: env.OAUTH_KV };
}

/** Fake rate-limit binding: allows `allowed` calls per key, then denies. Records keys seen. */
export function fakeLimiter(allowed: number): Limiter & { keys: string[] } {
  const counts = new Map<string, number>();
  const keys: string[] = [];
  return {
    keys,
    async limit({ key }) {
      keys.push(key);
      const n = (counts.get(key) ?? 0) + 1;
      counts.set(key, n);
      return { success: n <= allowed };
    },
  };
}

export function call(path: string, init: RequestInit = {}, envOverride: Record<string, unknown> = {}): Promise<Response> {
  return worker.fetch(new Request(`${BASE}${path}`, init), { ...testBindings(), ...envOverride } as typeof env);
}

export function api(path: string, secret: string | null, method = 'GET', body?: unknown): Promise<Response> {
  const headers: Record<string, string> = {};
  if (secret) headers.Authorization = `Bearer ${secret}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  return call(path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
}

export async function register(): Promise<{ userId: string; deviceSecret: string }> {
  const res = await call('/v1/register', { method: 'POST', body: '{}' });
  if (res.status !== 201) throw new Error(`register failed: ${res.status}`);
  return res.json();
}

export async function createToken(
  deviceSecret: string,
  scopes: string[] = ['read', 'write'],
  clientName = 'Claude',
): Promise<{ id: string; token: string; mcpUrl: string; connectorUrl: string }> {
  const body = { clientName, scopes };
  // Write access needs Pro or a trial. Tests that need writes start the trial
  // the same way the app does; tests about the paywall call the API directly.
  if (scopes.includes('write')) await startTrial(deviceSecret);
  const res = await api('/v1/tokens', deviceSecret, 'POST', body);
  if (res.status !== 201) throw new Error(`token failed: ${res.status} ${await res.text()}`);
  return res.json();
}

export async function startTrial(deviceSecret: string): Promise<Response> {
  return api('/v1/entitlement/trial', deviceSecret, 'POST');
}

export async function pushPlan(deviceSecret: string, plan: Plan = samplePlan(), baseVersion = 0): Promise<number> {
  const res = await api('/v1/plan', deviceSecret, 'PUT', { plan, baseVersion });
  if (res.status !== 200) throw new Error(`push failed: ${res.status} ${await res.text()}`);
  return ((await res.json()) as { version: number }).version;
}

export type Via = 'path' | 'bearer';
export const VIAS: Via[] = ['path', 'bearer'];

let rpcId = 0;

export function mcpRequest(token: string, via: Via, body: unknown, init: RequestInit = {}): Promise<Response> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    Accept: 'application/json, text/event-stream',
  };
  if (via === 'bearer') headers.Authorization = `Bearer ${token}`;
  return call(via === 'path' ? `/mcp/${token}` : '/mcp', {
    method: 'POST',
    headers,
    body: JSON.stringify(body),
    ...init,
  });
}

export async function rpc<T = Record<string, unknown>>(
  token: string,
  via: Via,
  method: string,
  params: Record<string, unknown> = {},
): Promise<{ result?: T; error?: { code: number; message: string } }> {
  const res = await mcpRequest(token, via, { jsonrpc: '2.0', id: ++rpcId, method, params });
  if (res.status !== 200) throw new Error(`rpc ${method} failed: ${res.status} ${await res.text()}`);
  return res.json();
}

export async function callTool(
  token: string,
  name: string,
  args: Record<string, unknown> = {},
  via: Via = 'path',
): Promise<CallToolResult> {
  const { result, error } = await rpc<CallToolResult>(token, via, 'tools/call', { name, arguments: args });
  if (error || !result) throw new Error(`tools/call ${name}: ${error?.message}`);
  return result;
}

export function toolText(result: CallToolResult): string {
  const first = result.content[0];
  if (first?.type !== 'text') throw new Error('expected text content');
  return first.text;
}

// `any` keeps assertions on arbitrary tool JSON terse; tests only.
export function toolJson(result: CallToolResult): any {
  if (result.isError) throw new Error(`tool error: ${toolText(result)}`);
  return JSON.parse(toolText(result));
}

function sets(prefix: string, count: number, weight: number, reps: number) {
  return Array.from({ length: count }, (_, i) => ({
    id: `${prefix}-${i}`,
    setNumber: i + 1,
    targetWeight: weight,
    targetReps: reps,
    unit: 'kg' as const,
    isCompleted: false,
    actualWeight: null,
    actualReps: null,
  }));
}

/** Same shape as the Flutter `Plan.toJson()`, plus an unknown field to check passthrough. */
export function samplePlan(): Plan {
  return {
    id: 'galpin-full-body',
    name: 'Full Body 3×',
    sourceCitation: 'Dr. Andy Galpin',
    whyFullBody: 'Miss a day and no muscle waits long',
    currentWeek: 2,
    totalWeeks: 12,
    futureField: { kept: true },
    workouts: [
      {
        id: 'workout-a',
        key: 'A',
        title: 'Workout A',
        subtitle: 'Full Body 3×',
        estimatedMinutes: 60,
        exercises: [
          {
            id: 'a-sq',
            name: 'Back squat',
            role: 'str',
            meta: '4×4 · 100 kg',
            restTargetSeconds: 180,
            sets: sets('a-sq', 4, 100, 4),
            changedByAi: false,
            aiChangeDescription: null,
            lastSessionMeta: null,
            weeksInPlan: 2,
            canProgress: true,
            variations: [],
          },
          {
            id: 'a-bp',
            name: 'Bench press',
            role: 'str',
            meta: '4×4 · 80 kg',
            restTargetSeconds: 180,
            sets: sets('a-bp', 4, 80, 4),
            changedByAi: false,
            aiChangeDescription: null,
            lastSessionMeta: null,
            weeksInPlan: 2,
            canProgress: false,
            variations: ['Close grip'],
          },
        ],
      },
      {
        id: 'workout-b',
        key: 'B',
        title: 'Workout B',
        subtitle: 'Full Body 3×',
        estimatedMinutes: 60,
        exercises: [
          {
            id: 'b-ohp',
            name: 'Overhead press',
            role: 'str',
            meta: '4×4 · 50 kg',
            restTargetSeconds: 180,
            sets: sets('b-ohp', 4, 50, 4),
            changedByAi: false,
            aiChangeDescription: null,
            lastSessionMeta: null,
            weeksInPlan: 2,
            canProgress: false,
            variations: [],
          },
          {
            id: 'b-curl',
            name: 'Bicep curl',
            role: 'hyp',
            meta: '3×12 · 15 kg',
            restTargetSeconds: 120,
            sets: sets('b-curl', 3, 15, 12),
            changedByAi: false,
            aiChangeDescription: null,
            lastSessionMeta: null,
            weeksInPlan: 4,
            canProgress: false,
            variations: [],
          },
        ],
      },
    ],
  };
}

export function sampleSession(id: string, endTime: string, sets: Array<[string, number, number]>): WorkoutSessionLog {
  const end = new Date(endTime);
  const start = new Date(end.getTime() - 3600_000);
  return {
    id,
    workoutKey: 'A',
    workoutTitle: 'Workout A',
    startTime: start.toISOString(),
    endTime: end.toISOString(),
    durationSeconds: 3600,
    totalVolumeKg: sets.reduce((v, [, w, r]) => v + w * r, 0),
    totalSets: sets.length,
    completedSets: sets.map(([name, weight, reps], i) => ({
      setId: `${id}-s${i}`,
      exerciseId: name === 'Back squat' ? 'a-sq' : 'a-bp',
      exerciseName: name,
      setNumber: i + 1,
      weight,
      reps,
      unit: 'kg',
      completedAt: end.toISOString(),
    })),
  };
}
