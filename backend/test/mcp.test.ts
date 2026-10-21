import { env } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import { writePlan } from '../src/db';
import {
  VIAS,
  api,
  call,
  callTool,
  createToken,
  mcpRequest,
  pushPlan,
  register,
  rpc,
  sampleSession,
  samplePlan,
  toolJson,
  toolText,
} from './helpers';

async function connected(scopes: string[] = ['read', 'write'], withPlan = true) {
  const user = await register();
  if (withPlan) await pushPlan(user.deviceSecret);
  const { token, id } = await createToken(user.deviceSecret, scopes);
  return { ...user, token, tokenId: id };
}

async function serverPlan(deviceSecret: string): Promise<any> {
  return ((await (await api('/v1/plan', deviceSecret)).json()) as any).plan;
}

const WRITE_TOOLS = ['update_exercise', 'add_exercise', 'remove_exercise', 'swap_exercise', 'create_plan'];

describe('MCP transport and auth', () => {
  for (const via of VIAS) {
    it(`initializes and lists tools via ${via}`, async () => {
      const { token } = await connected();
      const init = await rpc<any>(token, via, 'initialize', {
        protocolVersion: '2025-06-18',
        capabilities: {},
        clientInfo: { name: 'test', version: '1' },
      });
      expect(init.result.serverInfo.name).toBe('workout-planner');
      expect(init.result.capabilities.tools).toBeDefined();
      expect(init.result.instructions).toContain('get_plan');

      const initialized = await mcpRequest(token, via, { jsonrpc: '2.0', method: 'notifications/initialized' });
      expect(initialized.status).toBe(202);

      const list = await rpc<any>(token, via, 'tools/list');
      const names = list.result.tools.map((t: any) => t.name).sort();
      expect(names).toEqual(['get_history', 'get_plan', ...WRITE_TOOLS].sort());
      const update = list.result.tools.find((t: any) => t.name === 'update_exercise');
      expect(update.inputSchema.required).toEqual(expect.arrayContaining(['workoutKey', 'exerciseId', 'changes', 'rationale']));
      expect(update.description).toContain('kg');

      expect((await rpc<any>(token, via, 'ping')).result).toEqual({});
    });
  }

  it('is stateless: no session id, GET and DELETE are 405', async () => {
    const { token } = await connected();
    const res = await mcpRequest(token, 'path', {
      jsonrpc: '2.0',
      id: 1,
      method: 'initialize',
      params: { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 't', version: '1' } },
    });
    expect(res.headers.get('mcp-session-id')).toBeNull();
    expect(res.headers.get('content-type')).toContain('application/json');
    expect((await call(`/mcp/${token}`, { headers: { Accept: 'text/event-stream' } })).status).toBe(405);
    expect((await call(`/mcp/${token}`, { method: 'DELETE' })).status).toBe(405);
  });

  it('tolerates a client that only accepts application/json', async () => {
    const { token } = await connected();
    const res = await call(`/mcp/${token}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' }),
    });
    expect(res.status).toBe(200);
  });

  it('rejects missing, unknown and device tokens with 401 and revoked tokens with 403', async () => {
    const { token, tokenId, deviceSecret } = await connected();
    const ping = { jsonrpc: '2.0', id: 1, method: 'ping' };
    expect((await call('/mcp', { method: 'POST', body: JSON.stringify(ping) })).status).toBe(401);
    expect((await mcpRequest('wp_unknown', 'path', ping)).status).toBe(401);
    expect((await mcpRequest('wp_unknown', 'bearer', ping)).status).toBe(401);
    expect((await mcpRequest(deviceSecret, 'path', ping)).status).toBe(401);
    expect((await mcpRequest(deviceSecret, 'bearer', ping)).status).toBe(401);
    const unauthorized = await mcpRequest('wp_unknown', 'path', ping);
    expect(await unauthorized.json()).toEqual({ error: expect.any(String) });

    await api(`/v1/tokens/${tokenId}`, deviceSecret, 'DELETE');
    for (const via of VIAS) {
      const res = await mcpRequest(token, via, ping);
      expect(res.status).toBe(403);
      expect(await res.json()).toEqual({ error: expect.stringContaining('revoked') });
    }
  });

  it('reports unknown tools and invalid arguments as tool errors', async () => {
    const { token } = await connected();
    const unknown = await callTool(token, 'nope');
    expect(unknown.isError).toBe(true);
    const invalid = await callTool(token, 'update_exercise', { workoutKey: 'A', exerciseId: 'a-sq', changes: {}, rationale: 'x' });
    expect(invalid.isError).toBe(true);
    expect(toolText(invalid)).toContain('at least one field');
    const typo = await callTool(token, 'update_exercise', {
      workoutKey: 'A',
      exerciseId: 'a-sq',
      changes: { targetReps: 3 },
      rationale: 'x',
    });
    expect(typo.isError).toBe(true);
  });
});

describe('read tools', () => {
  for (const via of VIAS) {
    it(`get_plan returns version and plan via ${via}`, async () => {
      const { token } = await connected(['read']);
      const body = toolJson(await callTool(token, 'get_plan', {}, via));
      expect(body.version).toBe(1);
      expect(body.plan.workouts.map((w: any) => w.key)).toEqual(['A', 'B']);
    });
  }

  it('get_plan returns null before any sync', async () => {
    const { token } = await connected(['read'], false);
    expect(toolJson(await callTool(token, 'get_plan'))).toEqual({ version: 0, plan: null });
  });

  it('get_history returns sessions newest first with e1rm for sets of 5 reps or fewer', async () => {
    const { token, deviceSecret } = await connected(['read']);
    const sessions = [
      sampleSession('old', '2026-10-01T18:00:00Z', [['Back squat', 90, 5]]),
      sampleSession('new', '2026-10-20T18:00:00Z', [
        ['Back squat', 100, 4],
        ['Bench press', 60, 10],
      ]),
      sampleSession('mid', '2026-10-10T18:00:00Z', [['Bench press', 70, 8]]),
    ];
    for (const s of sessions) await api('/v1/sessions', deviceSecret, 'POST', s);

    const all = toolJson(await callTool(token, 'get_history', {}, 'bearer'));
    expect(all.sessions.map((s: any) => s.id)).toEqual(['new', 'mid', 'old']);
    const [squat, bench] = all.sessions[0].sets;
    expect(squat).toMatchObject({ exerciseName: 'Back squat', weight: 100, reps: 4, unit: 'kg', e1rm: 113.3 });
    expect(bench.e1rm).toBeUndefined();

    const limited = toolJson(await callTool(token, 'get_history', { limit: 1 }));
    expect(limited.sessions.map((s: any) => s.id)).toEqual(['new']);

    const filtered = toolJson(await callTool(token, 'get_history', { exerciseName: 'SQUAT' }));
    expect(filtered.sessions.map((s: any) => s.id)).toEqual(['new', 'old']);
    expect(filtered.sessions[0].sets).toHaveLength(1);

    expect((await callTool(token, 'get_history', { limit: 101 })).isError).toBe(true);
  });
});

describe('write tools', () => {
  it('read-only tokens are rejected on every write tool and the plan is untouched', async () => {
    const { token, deviceSecret } = await connected(['read']);
    const args: Record<string, Record<string, unknown>> = {
      update_exercise: { workoutKey: 'A', exerciseId: 'a-sq', changes: { reps: 3 }, rationale: 'x' },
      add_exercise: { workoutKey: 'A', exercise: { name: 'Plank', role: 'rot', sets: 3, reps: 1 }, rationale: 'x' },
      remove_exercise: { workoutKey: 'A', exerciseId: 'a-sq', rationale: 'x' },
      swap_exercise: { workoutKey: 'A', exerciseId: 'a-sq', newName: 'Front squat', rationale: 'x' },
      create_plan: {
        plan: { name: 'P', sourceCitation: 'c', totalWeeks: 4, workouts: [{ key: 'A', title: 'A', exercises: [{ name: 'Squat', role: 'str', sets: 3, reps: 5 }] }] },
        rationale: 'x',
      },
    };
    for (const name of WRITE_TOOLS) {
      for (const via of VIAS) {
        const result = await callTool(token, name, args[name], via);
        expect(result.isError, name).toBe(true);
        expect(toolText(result)).toContain('read-only');
      }
    }
    expect((await (await api('/v1/plan', deviceSecret)).json()) as any).toMatchObject({ version: 1 });
  });

  it('edit tools explain how to get a plan when none exists', async () => {
    const { token } = await connected(['read', 'write'], false);
    const result = await callTool(token, 'update_exercise', {
      workoutKey: 'A',
      exerciseId: 'a-sq',
      changes: { reps: 3 },
      rationale: 'x',
    });
    expect(result.isError).toBe(true);
    expect(toolText(result)).toContain('create_plan');
  });

  for (const via of VIAS) {
    it(`update_exercise rewrites sets, marks the exercise and records the change via ${via}`, async () => {
      const { token, userId, deviceSecret } = await connected();
      const result = toolJson(
        await callTool(
          token,
          'update_exercise',
          { workoutKey: 'a', exerciseId: 'a-sq', changes: { reps: 3, weight: 95 }, rationale: 'Bar speed dropped' },
          via,
        ),
      );
      expect(result.version).toBe(2);
      expect(result.summary).toBe('Back squat 4×4 @ 100 kg → 4×3 @ 95 kg');

      const plan = await serverPlan(deviceSecret);
      const squat = plan.workouts[0].exercises[0];
      expect(squat.meta).toBe('4×3 · 95 kg');
      expect(squat.changedByAi).toBe(true);
      expect(squat.aiChangeDescription).toBe('Back squat 4×4 @ 100 kg → 4×3 @ 95 kg — Bar speed dropped');
      expect(squat.sets.map((s: any) => [s.id, s.targetReps, s.targetWeight])).toEqual([
        ['a-sq-0', 3, 95],
        ['a-sq-1', 3, 95],
        ['a-sq-2', 3, 95],
        ['a-sq-3', 3, 95],
      ]);
      expect(plan.workouts[0].exercises[1].changedByAi).toBe(false);
      expect(plan.futureField).toEqual({ kept: true });

      const change = await env.DB.prepare('SELECT * FROM plan_changes WHERE user_id = ? AND version = 2')
        .bind(userId)
        .first<any>();
      expect(change).toMatchObject({ source: 'ai', client_name: 'Claude', rationale: 'Bar speed dropped' });
    });
  }

  it('update_exercise handles name, role, rest and set count changes', async () => {
    const { token, deviceSecret } = await connected();
    const r = toolJson(
      await callTool(token, 'update_exercise', {
        workoutKey: 'B',
        exerciseId: 'b-curl',
        changes: { name: 'Hammer curl', role: 'str', sets: 5, restTargetSeconds: 90 },
        rationale: 'Elbow comfort',
      }),
    );
    expect(r.summary).toBe('Bicep curl → Hammer curl, 3×12 → 5×12, rest 2:00 → 1:30, HYP → STR');
    const curl = (await serverPlan(deviceSecret)).workouts[1].exercises[1];
    expect(curl.sets).toHaveLength(5);
    expect(curl.sets.slice(0, 3).map((s: any) => s.id)).toEqual(['b-curl-0', 'b-curl-1', 'b-curl-2']);
    expect(new Set(curl.sets.map((s: any) => s.id)).size).toBe(5);
    expect(curl).toMatchObject({ name: 'Hammer curl', role: 'str', restTargetSeconds: 90, meta: '5×12 · 15 kg' });
  });

  it('unknown workout and exercise ids give isError results listing valid ids', async () => {
    const { token } = await connected();
    const badWorkout = await callTool(token, 'update_exercise', {
      workoutKey: 'Z',
      exerciseId: 'a-sq',
      changes: { reps: 3 },
      rationale: 'x',
    });
    expect(badWorkout.isError).toBe(true);
    expect(toolText(badWorkout)).toContain('A (Workout A), B (Workout B)');

    for (const name of ['update_exercise', 'remove_exercise', 'swap_exercise']) {
      const result = await callTool(token, name, {
        workoutKey: 'A',
        exerciseId: 'b-ohp',
        changes: { reps: 3 },
        newName: 'X',
        rationale: 'x',
      });
      expect(result.isError, name).toBe(true);
      expect(toolText(result)).toContain('a-sq (Back squat), a-bp (Bench press)');
      expect(toolText(result)).toContain('workout B');
    }
    const add = await callTool(token, 'add_exercise', {
      workoutKey: 'Q',
      exercise: { name: 'Plank', role: 'rot', sets: 3, reps: 1 },
      rationale: 'x',
    });
    expect(add.isError).toBe(true);
  });

  it('add_exercise inserts at a position with a new id and role-based rest', async () => {
    const { token, deviceSecret } = await connected();
    const r = toolJson(
      await callTool(token, 'add_exercise', {
        workoutKey: 'A',
        exercise: { name: 'Face pull', role: 'hyp', sets: 3, reps: 15, weight: 12.5 },
        position: 1,
        rationale: 'Shoulder health',
      }),
    );
    expect(r.summary).toBe('Added Face pull 3×15 @ 12.5 kg to Workout A');
    expect(r.exercise.id).toMatch(/^[0-9a-f-]{36}$/);
    const exercises = (await serverPlan(deviceSecret)).workouts[0].exercises;
    expect(exercises.map((e: any) => e.name)).toEqual(['Back squat', 'Face pull', 'Bench press']);
    expect(exercises[1]).toMatchObject({
      role: 'hyp',
      restTargetSeconds: 120,
      meta: '3×15 · 12.5 kg',
      changedByAi: true,
      weeksInPlan: 1,
    });
    expect(exercises[1].sets.every((s: any) => s.unit === 'kg' && s.targetReps === 15)).toBe(true);

    const end = toolJson(
      await callTool(token, 'add_exercise', {
        workoutKey: 'A',
        exercise: { name: 'Plank', role: 'rot', sets: 3, reps: 1 },
        rationale: 'Core',
      }),
    );
    expect(end.summary).toBe('Added Plank 3×1 to Workout A');
    expect((await serverPlan(deviceSecret)).workouts[0].exercises.at(-1).meta).toBe('3×1');
  });

  it('remove_exercise removes and summarises', async () => {
    const { token, deviceSecret } = await connected();
    const r = toolJson(await callTool(token, 'remove_exercise', { workoutKey: 'B', exerciseId: 'b-curl', rationale: 'Time' }));
    expect(r.summary).toBe('Removed Bicep curl from Workout B');
    expect((await serverPlan(deviceSecret)).workouts[1].exercises.map((e: any) => e.id)).toEqual(['b-ohp']);
  });

  it('swap_exercise renames, resets weeks in plan and returns guardrail tips', async () => {
    const { token, deviceSecret } = await connected();
    const early = toolJson(
      await callTool(token, 'swap_exercise', {
        workoutKey: 'B',
        exerciseId: 'b-ohp',
        newName: 'Close-grip press',
        rationale: 'Shoulder discomfort',
      }),
    );
    expect(early.summary).toBe('Swapped Overhead press → Close-grip press in Workout B');
    expect(early.guardrails).toMatchObject({ allowed: true, isMicroVariation: true, guardrailTriggered: 'LIFT_LEARNING_PERIOD' });
    const ohp = (await serverPlan(deviceSecret)).workouts[1].exercises[0];
    expect(ohp).toMatchObject({ name: 'Close-grip press', weeksInPlan: 1, changedByAi: true, meta: '4×4 · 50 kg' });

    // Non-blocking: a discouraged swap still applies.
    const late = toolJson(
      await callTool(token, 'swap_exercise', { workoutKey: 'B', exerciseId: 'b-curl', newName: 'Hammer curl', rationale: 'Variety' }),
    );
    expect(late.guardrails.allowed).toBe(true);
    const blocked = toolJson(
      await callTool(token, 'swap_exercise', { workoutKey: 'A', exerciseId: 'a-sq', newName: 'Leg press', rationale: 'Knees' }),
    );
    expect(blocked.guardrails.allowed).toBe(false);
    expect((await serverPlan(deviceSecret)).workouts[0].exercises[0].name).toBe('Leg press');
  });

  it('create_plan replaces the active plan in the current unit and is undoable', async () => {
    const { token, deviceSecret } = await connected();
    const r = toolJson(
      await callTool(token, 'create_plan', {
        plan: {
          name: 'Upper/Lower 4×',
          sourceCitation: 'Custom by Claude',
          totalWeeks: 8,
          workouts: [
            { key: 'U1', title: 'Upper 1', exercises: [{ name: 'Bench press', role: 'str', sets: 4, reps: 5, weight: 80 }] },
            { key: 'L1', title: 'Lower 1', exercises: [{ name: 'Back squat', role: 'str', sets: 4, reps: 5, weight: 100 }] },
          ],
        },
        rationale: 'More weekly frequency',
      }),
    );
    expect(r.version).toBe(2);
    expect(r.summary).toBe('New plan "Upper/Lower 4×": 2 workouts, 2 exercises');
    const plan = await serverPlan(deviceSecret);
    expect(plan).toMatchObject({ name: 'Upper/Lower 4×', currentWeek: 1, totalWeeks: 8, whyFullBody: 'More weekly frequency' });
    expect(plan.id).toMatch(/^[0-9a-f-]{36}$/);
    expect(plan.workouts.map((w: any) => w.key)).toEqual(['U1', 'L1']);
    expect(plan.workouts[0].id).toEqual(expect.any(String));
    expect(plan.workouts[0].exercises[0]).toMatchObject({ meta: '4×5 · 80 kg', restTargetSeconds: 180, changedByAi: true });

    const { changes } = (await (await api('/v1/changes', deviceSecret)).json()) as any;
    expect(changes[0].before.name).toBe('Full Body 3×');
    const undo = await api(`/v1/changes/${changes[0].id}/undo`, deviceSecret, 'POST');
    expect(((await undo.json()) as any).plan.name).toBe('Full Body 3×');
  });

  it('create_plan rejects duplicate workout keys', async () => {
    const { token } = await connected();
    const ex = [{ name: 'Squat', role: 'str', sets: 3, reps: 5 }];
    const result = await callTool(token, 'create_plan', {
      plan: { name: 'P', sourceCitation: 'c', totalWeeks: 4, workouts: [{ key: 'A', title: 'A', exercises: ex }, { key: 'a', title: 'B', exercises: ex }] },
      rationale: 'x',
    });
    expect(result.isError).toBe(true);
    expect(toolText(result)).toContain('unique');
  });

  it('a write that loses a race is recomputed on the latest plan', async () => {
    const { token, userId, deviceSecret } = await connected();
    await Promise.all([
      callTool(token, 'update_exercise', { workoutKey: 'A', exerciseId: 'a-sq', changes: { reps: 3 }, rationale: 'x' }),
      callTool(token, 'update_exercise', { workoutKey: 'A', exerciseId: 'a-bp', changes: { reps: 3 }, rationale: 'y' }),
    ]);
    const plan = await serverPlan(deviceSecret);
    expect(plan.workouts[0].exercises.map((e: any) => e.sets[0].targetReps)).toEqual([3, 3]);
    const versions = await env.DB.prepare('SELECT version FROM plan_changes WHERE user_id = ? ORDER BY version')
      .bind(userId)
      .all<{ version: number }>();
    expect(versions.results.map((r) => r.version)).toEqual([1, 2, 3]);
  });
});

describe('writePlan', () => {
  it('does not record a change when the conditional update misses', async () => {
    const { userId, deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const change = { source: 'app' as const, clientName: null, summary: 's', before: null, rationale: null };
    expect(await writePlan(env.DB, userId, 5, samplePlan(), change)).toBeNull();
    expect(await writePlan(env.DB, userId, 0, samplePlan(), change)).toBeNull();
    const rows = await env.DB.prepare('SELECT COUNT(*) AS n FROM plan_changes WHERE user_id = ?')
      .bind(userId)
      .first<{ n: number }>();
    expect(rows?.n).toBe(1);
    expect(await writePlan(env.DB, userId, 1, samplePlan(), change)).toBe(2);
  });
});
