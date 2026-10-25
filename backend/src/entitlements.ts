// Pure entitlement resolution. A row stores only the facts (when the trial
// ends, when paid time ends); the tier is derived on every read so an expired
// subscription cannot keep reporting Pro (docs/adr/0003-business-model-and-tier-gates.md).

export type Tier = 'free' | 'trial' | 'pro';
export type EntitlementSource = 'none' | 'trial' | 'store' | 'comp';

export interface Entitlement {
  tier: Tier;
  source: EntitlementSource;
  trialEndsAt: string | null;
  periodEndsAt: string | null;
  canWrite: boolean;
}

export const TRIAL_DAYS = 7;

export const FREE_ENTITLEMENT: Entitlement = {
  tier: 'free',
  source: 'none',
  trialEndsAt: null,
  periodEndsAt: null,
  canWrite: false,
};

export interface EntitlementRow {
  trial_started_at: string | null;
  trial_ends_at: string | null;
  pro_until: string | null;
  source: string;
  updated_at: string;
}

function future(value: string | null, now: Date): boolean {
  if (!value) return false;
  const time = Date.parse(value);
  return Number.isFinite(time) && time > now.getTime();
}

export function resolveEntitlement(row: EntitlementRow | null, now: Date = new Date()): Entitlement {
  if (!row) return FREE_ENTITLEMENT;
  const trialEndsAt = row.trial_ends_at;
  const periodEndsAt = row.pro_until;
  if (future(periodEndsAt, now)) {
    return {
      tier: 'pro',
      source: row.source === 'comp' ? 'comp' : 'store',
      trialEndsAt,
      periodEndsAt,
      canWrite: true,
    };
  }
  if (future(trialEndsAt, now)) {
    return { tier: 'trial', source: 'trial', trialEndsAt, periodEndsAt, canWrite: true };
  }
  return { tier: 'free', source: 'none', trialEndsAt, periodEndsAt, canWrite: false };
}

/** Trials are one per account, and only before any trial has started. */
export function trialAvailable(row: EntitlementRow | null): boolean {
  return !row || row.trial_started_at === null;
}

export function trialEndsAt(now: Date): { startedAt: string; endsAt: string } {
  const ends = new Date(now.getTime() + TRIAL_DAYS * 24 * 60 * 60 * 1000);
  return { startedAt: now.toISOString(), endsAt: ends.toISOString() };
}
