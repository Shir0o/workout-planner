import { env } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import { latestAppleExpiry, latestGoogleExpiry } from '../src/billing';
import { grantPro } from '../src/db';
import { resolveEntitlement, trialAvailable, type EntitlementRow } from '../src/entitlements';
import {
  api,
  call,
  callTool,
  createToken,
  pushPlan,
  register,
  startTrial,
  toolText,
} from './helpers';

const iso = (offsetMs: number) => new Date(Date.now() + offsetMs).toISOString();

/** A write-scoped token on a Free account: writes get held, not applied. */
async function freeWriteToken(deviceSecret: string): Promise<string> {
  const res = await api('/v1/tokens', deviceSecret, 'POST', { clientName: 'Claude', scopes: ['read', 'write'] });
  expect(res.status).toBe(201);
  return ((await res.json()) as { token: string }).token;
}
const DAY = 24 * 60 * 60 * 1000;

function row(overrides: Partial<EntitlementRow> = {}): EntitlementRow {
  return {
    trial_started_at: null,
    trial_ends_at: null,
    pro_until: null,
    source: 'none',
    updated_at: new Date().toISOString(),
    ...overrides,
  };
}

describe('resolveEntitlement', () => {
  it('is free without a row or with only past dates', () => {
    expect(resolveEntitlement(null).tier).toBe('free');
    expect(resolveEntitlement(row({ trial_ends_at: iso(-DAY) })).tier).toBe('free');
    expect(resolveEntitlement(row({ pro_until: iso(-DAY) })).tier).toBe('free');
  });

  it('reports an active trial, then free after it ends', () => {
    const trial = resolveEntitlement(row({ trial_started_at: iso(-DAY), trial_ends_at: iso(DAY) }));
    expect(trial).toMatchObject({ tier: 'trial', source: 'trial', canWrite: true });
    expect(resolveEntitlement(row({ trial_ends_at: iso(-1) }))).toMatchObject({ tier: 'free', canWrite: false });
  });

  it('prefers paid time, and falls back to a live trial after it lapses', () => {
    expect(resolveEntitlement(row({ pro_until: iso(DAY), source: 'store' }))).toMatchObject({
      tier: 'pro',
      source: 'store',
      canWrite: true,
    });
    expect(resolveEntitlement(row({ pro_until: iso(DAY), source: 'comp' })).source).toBe('comp');
    expect(
      resolveEntitlement(row({ pro_until: iso(-DAY), trial_ends_at: iso(DAY), source: 'store' })).tier,
    ).toBe('trial');
  });

  it('knows when a trial is still available', () => {
    expect(trialAvailable(null)).toBe(true);
    expect(trialAvailable(row({ trial_started_at: iso(-DAY) }))).toBe(false);
    expect(trialAvailable(row({ pro_until: iso(DAY) }))).toBe(true);
  });
});

describe('store receipt parsing', () => {
  it('takes the latest expiry for the purchased Apple product', () => {
    const body = {
      status: 0,
      latest_receipt_info: [
        { product_id: 'forma_pro_monthly', expires_date_ms: '1000' },
        { product_id: 'forma_pro_monthly', expires_date_ms: '3000' },
        { product_id: 'other', expires_date_ms: '9000' },
      ],
    };
    expect(latestAppleExpiry(body, 'forma_pro_monthly')).toBe(3000);
    expect(latestAppleExpiry({ ...body, status: 21007 }, 'forma_pro_monthly')).toBeNull();
  });

  it('accepts an active Google subscription and ignores an expired one', () => {
    const future = iso(DAY);
    expect(
      latestGoogleExpiry(
        { subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE', lineItems: [{ productId: 'forma_pro_yearly', expiryTime: future }] },
        'forma_pro_yearly',
      ),
    ).toBe(Date.parse(future));
    expect(
      latestGoogleExpiry(
        { subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED', lineItems: [{ expiryTime: future }] },
        'forma_pro_yearly',
      ),
    ).toBeNull();
  });
});

describe('/v1/entitlement', () => {
  it('starts free and allows one trial', async () => {
    const { deviceSecret } = await register();
    expect(await (await api('/v1/entitlement', deviceSecret)).json()).toMatchObject({
      tier: 'free',
      canWrite: false,
      trialAvailable: true,
    });

    const started = await startTrial(deviceSecret);
    expect(started.status).toBe(201);
    expect(await started.json()).toMatchObject({ tier: 'trial', canWrite: true, trialAvailable: false });

    const again = await startTrial(deviceSecret);
    expect(again.status).toBe(409);
    expect((await api('/v1/entitlement', deviceSecret)).status).toBe(200);
  });

  it('turns free again once paid time lapses', async () => {
    const { userId, deviceSecret } = await register();
    await grantPro(env.DB, userId, iso(DAY), 'store');
    expect(await (await api('/v1/entitlement', deviceSecret)).json()).toMatchObject({ tier: 'pro' });
    await grantPro(env.DB, userId, iso(-DAY), 'store');
    expect(await (await api('/v1/entitlement', deviceSecret)).json()).toMatchObject({
      tier: 'free',
      canWrite: false,
    });
  });

  it('refuses to verify a receipt when store credentials are absent', async () => {
    const { deviceSecret } = await register();
    const res = await api('/v1/entitlement/verify', deviceSecret, 'POST', {
      platform: 'ios',
      productId: 'forma_pro_monthly',
      receipt: 'abc',
    });
    expect(res.status).toBe(503);
    expect(await res.json()).toMatchObject({ code: 'billing_not_configured' });
  });
});

describe('Pro gate on MCP writes', () => {
  it('lets Free read but holds a write instead of applying it', async () => {
    const { deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const token = await freeWriteToken(deviceSecret);

    const plan = await callTool(token, 'get_plan');
    expect(plan.isError).toBeFalsy();

    const edit = await callTool(token, 'update_exercise', {
      workoutKey: 'A',
      exerciseId: 'a-sq',
      changes: { reps: 3 },
      rationale: 'Heavier triples',
    });
    expect(edit.isError).toBe(true);
    expect(toolText(edit)).toContain('Forma Pro');

    const held = (await (await api('/v1/held-edits', deviceSecret)).json()) as {
      edits: Array<{ id: string; summary: string; clientName: string }>;
    };
    expect(held.edits).toHaveLength(1);
    expect(held.edits[0]).toMatchObject({
      clientName: 'Claude',
      summary: expect.stringContaining('4×4 → 4×3'),
    });

    // The plan itself did not change.
    const stored = (await (await api('/v1/plan', deviceSecret)).json()) as any;
    expect(stored.version).toBe(1);
    expect(stored.plan.workouts[0].exercises[0].sets[0].targetReps).toBe(4);
  });

  it('applies the held edit after upgrading, then clears it', async () => {
    const { deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const token = await freeWriteToken(deviceSecret);
    await callTool(token, 'update_exercise', {
      workoutKey: 'A',
      exerciseId: 'a-sq',
      changes: { reps: 3 },
      rationale: 'Heavier triples',
    });
    const [held] = ((await (await api('/v1/held-edits', deviceSecret)).json()) as any).edits;

    expect((await api(`/v1/held-edits/${held.id}/apply`, deviceSecret, 'POST')).status).toBe(402);

    await startTrial(deviceSecret);
    const applied = await api(`/v1/held-edits/${held.id}/apply`, deviceSecret, 'POST');
    expect(applied.status).toBe(200);
    const body = (await applied.json()) as any;
    expect(body.version).toBe(2);
    expect(body.plan.workouts[0].exercises[0].sets[0].targetReps).toBe(3);
    expect(((await (await api('/v1/held-edits', deviceSecret)).json()) as any).edits).toEqual([]);
  });

  it('dismisses a held edit and 404s it afterwards', async () => {
    const { deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const token = await freeWriteToken(deviceSecret);
    await callTool(token, 'swap_exercise', {
      workoutKey: 'A',
      exerciseId: 'a-bp',
      newName: 'Close-grip bench press',
      rationale: 'Shoulder friendly',
    });
    const [held] = ((await (await api('/v1/held-edits', deviceSecret)).json()) as any).edits;

    expect((await api(`/v1/held-edits/${held.id}`, deviceSecret, 'DELETE')).status).toBe(204);
    expect(((await (await api('/v1/held-edits', deviceSecret)).json()) as any).edits).toEqual([]);
    expect((await api(`/v1/held-edits/${held.id}`, deviceSecret, 'DELETE')).status).toBe(404);
  });

  it('writes directly once the account has Pro', async () => {
    const { deviceSecret } = await register();
    await pushPlan(deviceSecret);
    await startTrial(deviceSecret);
    const { token } = await createToken(deviceSecret, ['read', 'write']);
    const edit = await callTool(token, 'update_exercise', {
      workoutKey: 'A',
      exerciseId: 'a-sq',
      changes: { reps: 3 },
      rationale: 'Heavier triples',
    });
    expect(edit.isError).toBeFalsy();
    expect(((await (await api('/v1/held-edits', deviceSecret)).json()) as any).edits).toEqual([]);
  });
});

describe('account recovery', () => {
  it('attaches a new device to the same account with a recovery code', async () => {
    const { userId, deviceSecret } = await register();
    await pushPlan(deviceSecret);
    const created = await api('/v1/account/recovery', deviceSecret, 'POST');
    expect(created.status).toBe(201);
    const { code } = (await created.json()) as { code: string };
    expect(code).toMatch(/^wpr_/);

    const recovered = await call('/v1/account/recover', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ code }),
    });
    expect(recovered.status).toBe(201);
    const body = (await recovered.json()) as { userId: string; deviceSecret: string };
    expect(body.userId).toBe(userId);
    expect((await api('/v1/plan', body.deviceSecret)).status).toBe(200);
    // The old device keeps working.
    expect((await api('/v1/plan', deviceSecret)).status).toBe(200);
  });

  it('rejects an unknown code', async () => {
    const res = await call('/v1/account/recover', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ code: 'wpr_not-a-real-code' }),
    });
    expect(res.status).toBe(401);
  });
});
