import { env } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import worker from '../src/index';
import type { Env } from '../src/models';
import {
  BASE,
  api,
  call,
  callTool,
  createToken,
  pushPlan,
  register,
  startTrial,
  sampleSession,
  samplePlan,
} from './helpers';

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function count(table: string, userId: string): Promise<number> {
  const column = table === 'users' ? 'id' : 'user_id';
  const row = await env.DB.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE ${column} = ?`)
    .bind(userId)
    .first<{ n: number }>();
  return row?.n ?? 0;
}

describe('health and routing', () => {
  it('serves /health without auth', async () => {
    const res = await call('/health');
    expect(res.status).toBe(200);
    expect(await res.json()).toMatchObject({ status: 'ok' });
  });

  it('answers CORS preflight and sets CORS headers on responses', async () => {
    const pre = await call('/v1/plan', { method: 'OPTIONS' });
    expect(pre.status).toBe(204);
    expect(pre.headers.get('Access-Control-Allow-Origin')).toBe('*');
    expect(pre.headers.get('Access-Control-Allow-Headers')).toContain('Authorization');
    const res = await call('/v1/plan');
    expect(res.headers.get('Access-Control-Allow-Origin')).toBe('*');
  });

  it('404s unknown routes and the removed SSE / per-user routes', async () => {
    const { deviceSecret } = await register();
    for (const path of ['/nope', '/u/abc/sse', '/u/abc/message', '/v1/unknown']) {
      const res = await api(path, deviceSecret);
      expect(res.status, path).toBe(404);
      expect(await res.json()).toHaveProperty('error');
    }
  });

  it('fails closed with 500 when the DB binding is missing', async () => {
    const res = await worker.fetch(
      new Request(`${BASE}/v1/plan`, { headers: { Authorization: 'Bearer wpd_x' } }),
      {} as Env,
    );
    expect(res.status).toBe(500);
    const mcp = await worker.fetch(new Request(`${BASE}/mcp/wp_x`, { method: 'POST' }), {} as Env);
    expect(mcp.status).toBe(500);
  });
});

describe('POST /v1/register', () => {
  it('creates a user with a prefixed device secret stored only as a hash', async () => {
    const res = await call('/v1/register', { method: 'POST', body: '{}' });
    expect(res.status).toBe(201);
    const body = (await res.json()) as { userId: string; deviceSecret: string };
    expect(Object.keys(body).sort()).toEqual(['deviceSecret', 'userId']);
    expect(body.deviceSecret).toMatch(/^wpd_[A-Za-z0-9_-]{43}$/);
    const device = await env.DB.prepare('SELECT * FROM devices WHERE user_id = ?')
      .bind(body.userId)
      .first<{ secret_hash: string }>();
    expect(device?.secret_hash).toBe(await sha256Hex(body.deviceSecret));
  });

  it('accepts an empty body and rejects other methods', async () => {
    expect((await call('/v1/register', { method: 'POST' })).status).toBe(201);
    expect((await call('/v1/register')).status).toBe(405);
  });
});

describe('device auth', () => {
  it('rejects missing, malformed and unknown secrets with 401', async () => {
    expect((await api('/v1/plan', null)).status).toBe(401);
    expect((await call('/v1/plan', { headers: { Authorization: 'Basic abc' } })).status).toBe(401);
    expect((await api('/v1/plan', 'wpd_doesnotexist')).status).toBe(401);
    const res = await api('/v1/plan', 'garbage');
    expect(res.status).toBe(401);
    expect(await res.json()).toEqual({ error: expect.any(String) });
  });

  it('does not accept an AI token on the app API', async () => {
    const { deviceSecret } = await register();
    const { token } = await createToken(deviceSecret);
    expect((await api('/v1/plan', token)).status).toBe(401);
  });

  it('stops working after the account is deleted', async () => {
    const { deviceSecret } = await register();
    expect((await api('/v1/account', deviceSecret, 'DELETE')).status).toBe(204);
    expect((await api('/v1/plan', deviceSecret)).status).toBe(401);
  });
});

describe('/v1/plan', () => {
  it('returns null and version 0 before the first push', async () => {
    const { deviceSecret } = await register();
    const res = await api('/v1/plan', deviceSecret);
    expect(await res.json()).toEqual({ plan: null, version: 0 });
  });

  it('stores the plan as a template, keeping unknown fields, and bumps the version', async () => {
    const { deviceSecret } = await register();
    const plan = samplePlan();
    plan.workouts[0].exercises[0].sets[0] = {
      ...plan.workouts[0].exercises[0].sets[0],
      isCompleted: true,
      actualWeight: 102.5,
      actualReps: 5,
    };
    const res = await api('/v1/plan', deviceSecret, 'PUT', { plan, baseVersion: 0 });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ version: 1 });

    const got = (await (await api('/v1/plan', deviceSecret)).json()) as { plan: any; version: number };
    expect(got.version).toBe(1);
    expect(got.plan.futureField).toEqual({ kept: true });
    expect(got.plan.workouts[0].exercises[0].sets[0]).toMatchObject({
      isCompleted: false,
      actualWeight: null,
      actualReps: null,
    });

    expect(await pushPlan(deviceSecret, samplePlan(), 1)).toBe(2);
    const change = await env.DB.prepare(
      "SELECT source, version, before_json FROM plan_changes WHERE source = 'app' ORDER BY created_at DESC LIMIT 1",
    ).first<{ source: string; version: number; before_json: string | null }>();
    expect(change?.source).toBe('app');
  });

  it('returns 409 with the server copy on a stale baseVersion', async () => {
    const { deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const edited = samplePlan();
    edited.name = 'Edited on another device';
    await pushPlan(deviceSecret, edited, 1);

    const res = await api('/v1/plan', deviceSecret, 'PUT', { plan: samplePlan(), baseVersion: 1 });
    expect(res.status).toBe(409);
    const body = (await res.json()) as { error: string; plan: any; version: number };
    expect(body.version).toBe(2);
    expect(body.plan.name).toBe('Edited on another device');
    expect(body.error).toBeTypeOf('string');

    const first = await api('/v1/plan', deviceSecret, 'PUT', { plan: samplePlan(), baseVersion: 0 });
    expect(first.status).toBe(409);
  });

  it('lets only one of two concurrent writes with the same base win', async () => {
    const { userId, deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const [a, b] = await Promise.all([
      api('/v1/plan', deviceSecret, 'PUT', { plan: samplePlan(), baseVersion: 1 }),
      api('/v1/plan', deviceSecret, 'PUT', { plan: samplePlan(), baseVersion: 1 }),
    ]);
    expect([a.status, b.status].sort()).toEqual([200, 409]);
    expect(await count('plan_changes', userId)).toBe(2);
  });

  it('validates the body', async () => {
    const { deviceSecret } = await register();
    const bad = await api('/v1/plan', deviceSecret, 'PUT', { plan: { name: 'x' }, baseVersion: 0 });
    expect(bad.status).toBe(400);
    expect(((await bad.json()) as { error: string }).error).toContain('plan.id');
    expect((await api('/v1/plan', deviceSecret, 'PUT', { plan: samplePlan() })).status).toBe(400);
    const notJson = await call('/v1/plan', {
      method: 'PUT',
      headers: { Authorization: `Bearer ${deviceSecret}` },
      body: '{nope',
    });
    expect(notJson.status).toBe(400);
  });
});

describe('POST /v1/sessions', () => {
  it('is idempotent on id and updates an edited session', async () => {
    const { userId, deviceSecret } = await register();
    const log = sampleSession('s1', '2026-10-20T18:00:00.000Z', [['Back squat', 100, 4]]);
    for (let i = 0; i < 2; i++) {
      const res = await api('/v1/sessions', deviceSecret, 'POST', log);
      expect(res.status).toBe(200);
      expect(await res.json()).toEqual({});
    }
    expect(await count('sessions', userId)).toBe(1);

    const edited = { ...log, totalVolumeKg: 999 };
    await api('/v1/sessions', deviceSecret, 'POST', edited);
    const row = await env.DB.prepare('SELECT session_json FROM sessions WHERE user_id = ?')
      .bind(userId)
      .first<{ session_json: string }>();
    expect(JSON.parse(row!.session_json).totalVolumeKg).toBe(999);
  });

  it('accepts Dart local timestamps without an offset', async () => {
    const { deviceSecret } = await register();
    const log = {
      ...sampleSession('s2', '2026-10-20T18:00:00.000Z', []),
      startTime: '2026-10-20T17:00:00.000',
      endTime: '2026-10-20T18:00:00.000',
    };
    expect((await api('/v1/sessions', deviceSecret, 'POST', log)).status).toBe(200);
  });

  it('rejects invalid logs', async () => {
    const { deviceSecret } = await register();
    const res = await api('/v1/sessions', deviceSecret, 'POST', { id: 's1', endTime: 'not a date' });
    expect(res.status).toBe(400);
  });

  it('downloads history newest first and deletes one session', async () => {
    const { deviceSecret } = await register();
    await api('/v1/sessions', deviceSecret, 'POST', sampleSession('s1', '2026-10-20T18:00:00Z', [['Back squat', 100, 4]]));
    await api('/v1/sessions', deviceSecret, 'POST', sampleSession('s2', '2026-10-22T18:00:00Z', [['Back squat', 105, 4]]));

    const listed = await api('/v1/sessions?limit=10', deviceSecret);
    expect(listed.status).toBe(200);
    const body = (await listed.json()) as { sessions: Array<{ id: string }> };
    expect(body.sessions.map((s) => s.id)).toEqual(['s2', 's1']);

    expect((await api('/v1/sessions/s1', deviceSecret, 'DELETE')).status).toBe(204);
    const after = (await (await api('/v1/sessions', deviceSecret)).json()) as { sessions: Array<{ id: string }> };
    expect(after.sessions.map((s) => s.id)).toEqual(['s2']);

    expect((await api('/v1/sessions?limit=9999', deviceSecret)).status).toBe(400);
  });
});

describe('/v1/changes', () => {
  it('lists AI changes after sinceVersion, oldest first, in the PlanChange shape', async () => {
    const { deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const { token } = await createToken(deviceSecret);
    const edit = (reps: number) =>
      callTool(token, 'update_exercise', {
        workoutKey: 'A',
        exerciseId: 'a-sq',
        changes: { reps },
        rationale: 'Fatigue',
      });
    await edit(3);
    await pushPlan(deviceSecret, samplePlan(), 2); // app change, not listed
    await edit(2);

    const all = (await (await api('/v1/changes?sinceVersion=0', deviceSecret)).json()) as any;
    expect(all.version).toBe(4);
    expect(all.plan.name).toBe('Full Body 3×');
    expect(all.changes.map((c: any) => c.version)).toEqual([2, 4]);
    const c = all.changes[0];
    expect(Object.keys(c).sort()).toEqual(
      ['after', 'before', 'clientName', 'createdAt', 'id', 'rationale', 'source', 'summary', 'undoneAt', 'version'].sort(),
    );
    expect(c).toMatchObject({
      source: 'ai',
      clientName: 'Claude',
      summary: 'Back squat 4×4 → 4×3',
      rationale: 'Fatigue',
      version: 2,
      undoneAt: null,
    });
    expect(typeof c.before).toBe('object');
    expect(c.before.workouts[0].exercises[0].sets).toHaveLength(4);
    expect(c.after.workouts[0].exercises[0].sets[0].targetReps).toBe(3);
    expect(Number.isNaN(Date.parse(c.createdAt))).toBe(false);

    const since = (await (await api('/v1/changes?sinceVersion=2', deviceSecret)).json()) as any;
    expect(since.changes.map((x: any) => x.version)).toEqual([4]);
    const none = (await (await api('/v1/changes', deviceSecret)).json()) as any;
    expect(none.changes).toHaveLength(2);
  });

  it('returns an empty list and null plan for a new user', async () => {
    const { deviceSecret } = await register();
    const res = await api('/v1/changes?sinceVersion=0', deviceSecret);
    expect(await res.json()).toEqual({ version: 0, plan: null, changes: [] });
  });

  it('rejects a bad sinceVersion', async () => {
    const { deviceSecret } = await register();
    expect((await api('/v1/changes?sinceVersion=-1', deviceSecret)).status).toBe(400);
    expect((await api('/v1/changes?sinceVersion=abc', deviceSecret)).status).toBe(400);
  });
});

describe('POST /v1/changes/:id/undo', () => {
  async function setup() {
    const user = await register();
    await pushPlan(user.deviceSecret);
    const { token } = await createToken(user.deviceSecret);
    await callTool(token, 'update_exercise', {
      workoutKey: 'A',
      exerciseId: 'a-sq',
      changes: { sets: 3 },
      rationale: 'Deload',
    });
    const { changes } = (await (await api('/v1/changes', user.deviceSecret)).json()) as any;
    return { ...user, token, change: changes[0] };
  }

  it('restores the plan before the change as a new version', async () => {
    const { deviceSecret, change } = await setup();
    const res = await api(`/v1/changes/${change.id}/undo`, deviceSecret, 'POST');
    expect(res.status).toBe(200);
    const body = (await res.json()) as any;
    expect(body.version).toBe(3);
    expect(body.plan.workouts[0].exercises[0].sets).toHaveLength(4);
    expect(body.plan).toEqual(change.before);

    const { changes } = (await (await api('/v1/changes', deviceSecret)).json()) as any;
    expect(changes[0].undoneAt).toEqual(expect.any(String));
  });

  it('returns 409 when a later version exists, including for a second undo', async () => {
    const { userId, deviceSecret, change } = await setup();
    await pushPlan(deviceSecret, samplePlan(), 2);
    const res = await api(`/v1/changes/${change.id}/undo`, deviceSecret, 'POST');
    expect(res.status).toBe(409);
    expect(await res.json()).toMatchObject({ error: expect.any(String), version: 3 });
    const row = await env.DB.prepare('SELECT undone_at FROM plan_changes WHERE id = ?')
      .bind(change.id)
      .first<{ undone_at: string | null }>();
    expect(row?.undone_at).toBeNull();
    expect(await count('plan_changes', userId)).toBe(3); // seed push, AI edit, second push

    const fresh = await setup();
    expect((await api(`/v1/changes/${fresh.change.id}/undo`, fresh.deviceSecret, 'POST')).status).toBe(200);
    expect((await api(`/v1/changes/${fresh.change.id}/undo`, fresh.deviceSecret, 'POST')).status).toBe(409);
  });

  it("404s unknown ids and other users' changes", async () => {
    const { change } = await setup();
    const other = await register();
    expect((await api(`/v1/changes/${change.id}/undo`, other.deviceSecret, 'POST')).status).toBe(404);
    expect((await api('/v1/changes/nope/undo', other.deviceSecret, 'POST')).status).toBe(404);
  });

  it('refuses to undo the change that created the first plan', async () => {
    const { deviceSecret } = await register();
    const { token } = await createToken(deviceSecret);
    await callTool(token, 'create_plan', {
      plan: {
        name: 'Starter',
        sourceCitation: 'Custom',
        totalWeeks: 8,
        workouts: [{ key: 'A', title: 'Workout A', exercises: [{ name: 'Squat', role: 'str', sets: 3, reps: 5 }] }],
      },
      rationale: 'New lifter',
    });
    const { changes } = (await (await api('/v1/changes', deviceSecret)).json()) as any;
    expect(changes[0].before).toBeNull();
    expect((await api(`/v1/changes/${changes[0].id}/undo`, deviceSecret, 'POST')).status).toBe(400);
  });
});

describe('/v1/tokens', () => {
  it('creates a token shown once, stored as a hash, with an MCP URL', async () => {
    const { userId, deviceSecret } = await register();
    await startTrial(deviceSecret);
    const res = await api('/v1/tokens', deviceSecret, 'POST', { clientName: 'Claude', scopes: ['read', 'write'] });
    expect(res.status).toBe(201);
    const body = (await res.json()) as { id: string; token: string; mcpUrl: string; connectorUrl: string };
    expect(Object.keys(body).sort()).toEqual(['connectorUrl', 'id', 'mcpUrl', 'token']);
    expect(body.token).toMatch(/^wp_[A-Za-z0-9_-]{43}$/);
    expect(body.mcpUrl).toBe(`${BASE}/mcp/${body.token}`);
    expect(body.connectorUrl).toBe(`${BASE}/mcp`);
    const row = await env.DB.prepare('SELECT token_hash FROM api_tokens WHERE user_id = ?')
      .bind(userId)
      .first<{ token_hash: string }>();
    expect(row?.token_hash).toBe(await sha256Hex(body.token));

    const list = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
    expect(list).toEqual([
      {
        id: body.id,
        clientName: 'Claude',
        scopes: ['read', 'write'],
        createdAt: expect.any(String),
        lastUsedAt: null,
        revoked: false,
      },
    ]);
    expect(JSON.stringify(list)).not.toContain(body.token);
  });

  it('validates clientName and scopes', async () => {
    const { deviceSecret } = await register();
    const bad = [
      { clientName: '', scopes: ['read'] },
      { clientName: 'X', scopes: [] },
      { clientName: 'X', scopes: ['write'] },
      { clientName: 'X', scopes: ['admin'] },
      { scopes: ['read'] },
    ];
    for (const body of bad) {
      expect((await api('/v1/tokens', deviceSecret, 'POST', body)).status, JSON.stringify(body)).toBe(400);
    }
  });

  it('records lastUsedAt when the token is used', async () => {
    const { deviceSecret } = await register();
    const { token } = await createToken(deviceSecret, ['read']);
    await callTool(token, 'get_plan');
    const [t] = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
    expect(t.lastUsedAt).toEqual(expect.any(String));
  });

  it('PATCH changes scopes', async () => {
    const { deviceSecret } = await register();
    await startTrial(deviceSecret);
    const { id, token } = await createToken(deviceSecret, ['read']);
    const res = await api(`/v1/tokens/${id}`, deviceSecret, 'PATCH', { scopes: ['read', 'write'] });
    expect(res.status).toBe(200);
    expect(await res.json()).toMatchObject({ id, scopes: ['read', 'write'], revoked: false });
    await pushPlan(deviceSecret);
    const result = await callTool(token, 'remove_exercise', { workoutKey: 'B', exerciseId: 'b-curl', rationale: 'x' });
    expect(result.isError).toBeFalsy();

    expect((await api(`/v1/tokens/${id}`, deviceSecret, 'PATCH', { scopes: ['write'] })).status).toBe(400);
    expect((await api('/v1/tokens/nope', deviceSecret, 'PATCH', { scopes: ['read'] })).status).toBe(404);
  });

  it('DELETE revokes one token; revoked tokens get 403 and cannot be patched', async () => {
    const { deviceSecret } = await register();
    const a = await createToken(deviceSecret, ['read'], 'ChatGPT');
    const b = await createToken(deviceSecret, ['read'], 'Claude');
    expect((await api(`/v1/tokens/${a.id}`, deviceSecret, 'DELETE')).status).toBe(204);

    const list = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
    expect(list.map((t) => [t.clientName, t.revoked])).toEqual([
      ['ChatGPT', true],
      ['Claude', false],
    ]);
    expect((await api(`/v1/tokens/${a.id}`, deviceSecret, 'PATCH', { scopes: ['read'] })).status).toBe(403);
    expect((await api('/v1/tokens/nope', deviceSecret, 'DELETE')).status).toBe(404);
    expect((await callTool(b.token, 'get_plan')).isError).toBeFalsy();
  });

  it('DELETE /v1/tokens revokes all', async () => {
    const { deviceSecret } = await register();
    await createToken(deviceSecret);
    await createToken(deviceSecret);
    expect((await api('/v1/tokens', deviceSecret, 'DELETE')).status).toBe(204);
    const list = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
    expect(list.every((t) => t.revoked)).toBe(true);
  });

  it("cannot see or touch another user's tokens", async () => {
    const owner = await register();
    const other = await register();
    const { id } = await createToken(owner.deviceSecret);
    expect(await (await api('/v1/tokens', other.deviceSecret)).json()).toEqual([]);
    expect((await api(`/v1/tokens/${id}`, other.deviceSecret, 'DELETE')).status).toBe(404);
    expect((await api(`/v1/tokens/${id}`, other.deviceSecret, 'PATCH', { scopes: ['read'] })).status).toBe(404);
  });
});

describe('DELETE /v1/account', () => {
  it('deletes the user and cascades to every table', async () => {
    const { userId, deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const { token } = await createToken(deviceSecret);
    await callTool(token, 'update_exercise', { workoutKey: 'A', exerciseId: 'a-sq', changes: { reps: 3 }, rationale: 'x' });
    await api('/v1/sessions', deviceSecret, 'POST', sampleSession('s1', '2026-10-20T18:00:00Z', [['Back squat', 100, 4]]));
    const tables = ['users', 'devices', 'api_tokens', 'plans', 'sessions', 'plan_changes'];
    for (const t of tables) expect(await count(t, userId), t).toBeGreaterThan(0);

    const other = await register();
    await pushPlan(other.deviceSecret);

    expect((await api('/v1/account', deviceSecret, 'DELETE')).status).toBe(204);
    for (const t of tables) expect(await count(t, userId), t).toBe(0);
    expect(await count('plans', other.userId)).toBe(1);
    expect((await call(`/mcp/${token}`, { method: 'POST' })).status).toBe(401);
  });
});

describe('malformed paths', () => {
  it('answers 400 rather than 500 for bad percent-encoding', async () => {
    const { deviceSecret } = await register();
    expect((await api('/v1/tokens/%E0%A4%A', deviceSecret, 'DELETE')).status).toBe(400);
    expect((await call('/mcp/%E0%A4%A', { method: 'POST' })).status).toBe(400);
  });
});

describe('request limits and history pruning', () => {
  const big = () => ({ plan: { ...samplePlan(), whyFullBody: 'x'.repeat(300 * 1024) }, baseVersion: 0 });

  it('rejects oversize bodies with 413 (Content-Length present)', async () => {
    const { deviceSecret } = await register();
    const res = await api('/v1/plan', deviceSecret, 'PUT', big());
    expect(res.status).toBe(413);
    expect(await res.json()).toHaveProperty('error');
  });

  it('rejects oversize bodies with 413 without trusting Content-Length', async () => {
    const { deviceSecret } = await register();
    const payload = new TextEncoder().encode(JSON.stringify(big()));
    const body = new ReadableStream({
      start(c) {
        c.enqueue(payload);
        c.close();
      },
    });
    const res = await call('/v1/plan', {
      method: 'PUT',
      headers: { Authorization: `Bearer ${deviceSecret}`, 'Content-Type': 'application/json' },
      body,
      // @ts-expect-error duplex is required for streaming request bodies
      duplex: 'half',
    });
    expect(res.status).toBe(413);
  });

  it('returns 400 for over-limit arrays and strings', async () => {
    const { deviceSecret } = await register();
    const tooManyWorkouts = samplePlan();
    tooManyWorkouts.workouts = Array.from({ length: 15 }, (_, i) => ({ ...samplePlan().workouts[0], id: `w${i}`, key: `K${i}` }));
    const tooManySets = samplePlan();
    tooManySets.workouts[0].exercises[0].sets = Array.from({ length: 21 }, (_, i) => ({
      ...samplePlan().workouts[0].exercises[0].sets[0],
      id: `s${i}`,
    }));
    const longName = samplePlan();
    longName.name = 'n'.repeat(201);
    for (const plan of [tooManyWorkouts, tooManySets, longName]) {
      expect((await api('/v1/plan', deviceSecret, 'PUT', { plan, baseVersion: 0 })).status).toBe(400);
    }
    const session = sampleSession('s1', '2026-01-01T10:00:00Z', [['a-sq', 100, 5]]);
    session.completedSets = Array.from({ length: 301 }, (_, i) => ({ ...session.completedSets[0], setId: `x${i}` }));
    expect((await api('/v1/sessions', deviceSecret, 'POST', session)).status).toBe(400);
  });

  it('accepts a full-size Galpin-like plan', async () => {
    const { deviceSecret } = await register();
    const plan = samplePlan();
    const ex = plan.workouts[0].exercises[0];
    plan.workouts = Array.from({ length: 3 }, (_, w) => ({
      ...plan.workouts[0],
      id: `w${w}`,
      key: 'ABC'[w],
      exercises: Array.from({ length: 12 }, (_, e) => ({
        ...ex,
        id: `w${w}e${e}`,
        sets: Array.from({ length: 5 }, (_, s) => ({ ...ex.sets[0], id: `w${w}e${e}s${s}`, setNumber: s + 1 })),
      })),
    }));
    expect((await api('/v1/plan', deviceSecret, 'PUT', { plan, baseVersion: 0 })).status).toBe(200);
  });

  it('keeps the newest 50 plan_changes per user and 404s undo of a pruned change', async () => {
    const { userId, deviceSecret } = await register();
    let version = 0;
    for (let i = 0; i < 55; i++) {
      const plan = samplePlan();
      plan.name = `v${i}`;
      version = await pushPlan(deviceSecret, plan, version);
    }
    expect(await count('plan_changes', userId)).toBe(50);
    const { results } = await env.DB.prepare('SELECT version FROM plan_changes WHERE user_id = ? ORDER BY version')
      .bind(userId)
      .all<{ version: number }>();
    expect(results.map((r) => r.version)).toEqual(Array.from({ length: 50 }, (_, i) => i + 6));
    // A different user's history is untouched by pruning.
    const other = await register();
    await pushPlan(other.deviceSecret);
    expect(await count('plan_changes', other.userId)).toBe(1);
  });

  it('404s undo for a change that was pruned', async () => {
    const { userId, deviceSecret } = await register();
    const { token } = await createToken(deviceSecret);
    await pushPlan(deviceSecret);
    await callTool(token, 'update_exercise', { workoutKey: 'A', exerciseId: 'a-sq', changes: { sets: 3 }, rationale: 'r' });
    const { changes } = (await (await api('/v1/changes', deviceSecret)).json()) as any;
    let version = 2;
    for (let i = 0; i < 50; i++) version = await pushPlan(deviceSecret, samplePlan(), version);
    expect(await count('plan_changes', userId)).toBe(50);
    expect((await api(`/v1/changes/${changes[0].id}/undo`, deviceSecret, 'POST')).status).toBe(404);
  });
});
