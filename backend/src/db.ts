import type { Scope } from './models.js';
import type { Plan, WorkoutSessionLog } from './schemas.js';

const now = () => new Date().toISOString();

// ---- users & devices ----

export async function createUser(db: D1Database, userId: string, deviceSecretHash: string): Promise<void> {
  const ts = now();
  await db.batch([
    db.prepare('INSERT INTO users (id, created_at) VALUES (?, ?)').bind(userId, ts),
    db
      .prepare('INSERT INTO devices (secret_hash, user_id, created_at, last_seen_at) VALUES (?, ?, ?, ?)')
      .bind(deviceSecretHash, userId, ts, ts),
  ]);
}

export async function findDeviceUser(db: D1Database, secretHash: string): Promise<string | null> {
  const row = await db
    .prepare('SELECT user_id FROM devices WHERE secret_hash = ?')
    .bind(secretHash)
    .first<{ user_id: string }>();
  return row?.user_id ?? null;
}

export async function touchDevice(db: D1Database, secretHash: string): Promise<void> {
  await db.prepare('UPDATE devices SET last_seen_at = ? WHERE secret_hash = ?').bind(now(), secretHash).run();
}

export async function deleteUser(db: D1Database, userId: string): Promise<void> {
  // Every other table references users(id) ON DELETE CASCADE.
  await db.prepare('DELETE FROM users WHERE id = ?').bind(userId).run();
}

// ---- AI tokens ----

export interface TokenSummary {
  id: string;
  clientName: string;
  scopes: Scope[];
  createdAt: string;
  lastUsedAt: string | null;
  revoked: boolean;
}

interface TokenRow {
  id: string;
  user_id: string;
  client_name: string;
  scopes: string;
  created_at: string;
  last_used_at: string | null;
  revoked_at: string | null;
}

function parseScopes(raw: string): Scope[] {
  const parsed: unknown = JSON.parse(raw);
  if (!Array.isArray(parsed)) return [];
  return parsed.filter((s): s is Scope => s === 'read' || s === 'write');
}

function toSummary(row: TokenRow): TokenSummary {
  return {
    id: row.id,
    clientName: row.client_name,
    scopes: parseScopes(row.scopes),
    createdAt: row.created_at,
    lastUsedAt: row.last_used_at,
    revoked: row.revoked_at !== null,
  };
}

export async function findAiToken(
  db: D1Database,
  tokenHash: string,
): Promise<{ id: string; userId: string; clientName: string; scopes: Scope[]; revokedAt: string | null } | null> {
  const row = await db.prepare('SELECT * FROM api_tokens WHERE token_hash = ?').bind(tokenHash).first<TokenRow>();
  if (!row) return null;
  return {
    id: row.id,
    userId: row.user_id,
    clientName: row.client_name,
    scopes: parseScopes(row.scopes),
    revokedAt: row.revoked_at,
  };
}

export async function touchAiToken(db: D1Database, tokenId: string): Promise<void> {
  await db.prepare('UPDATE api_tokens SET last_used_at = ? WHERE id = ?').bind(now(), tokenId).run();
}

export async function insertToken(
  db: D1Database,
  token: { id: string; tokenHash: string; userId: string; clientName: string; scopes: Scope[] },
): Promise<void> {
  await db
    .prepare(
      'INSERT INTO api_tokens (id, token_hash, user_id, client_name, scopes, created_at) VALUES (?, ?, ?, ?, ?, ?)',
    )
    .bind(token.id, token.tokenHash, token.userId, token.clientName, JSON.stringify(token.scopes), now())
    .run();
}

export async function listTokens(db: D1Database, userId: string): Promise<TokenSummary[]> {
  const { results } = await db
    .prepare('SELECT * FROM api_tokens WHERE user_id = ? ORDER BY created_at, id')
    .bind(userId)
    .all<TokenRow>();
  return results.map(toSummary);
}

export async function getToken(db: D1Database, userId: string, tokenId: string): Promise<TokenSummary | null> {
  const row = await db
    .prepare('SELECT * FROM api_tokens WHERE user_id = ? AND id = ?')
    .bind(userId, tokenId)
    .first<TokenRow>();
  return row ? toSummary(row) : null;
}

export async function updateTokenScopes(db: D1Database, userId: string, tokenId: string, scopes: Scope[]): Promise<void> {
  await db
    .prepare('UPDATE api_tokens SET scopes = ? WHERE user_id = ? AND id = ?')
    .bind(JSON.stringify(scopes), userId, tokenId)
    .run();
}

export async function revokeTokens(db: D1Database, userId: string, tokenId?: string): Promise<void> {
  const sql = 'UPDATE api_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL';
  const stmt = tokenId
    ? db.prepare(`${sql} AND id = ?`).bind(now(), userId, tokenId)
    : db.prepare(sql).bind(now(), userId);
  await stmt.run();
}

// ---- plan & changes ----

export interface StoredPlan {
  plan: Plan | null;
  version: number;
}

export async function getPlan(db: D1Database, userId: string): Promise<StoredPlan> {
  const row = await db
    .prepare('SELECT plan_json, version FROM plans WHERE user_id = ?')
    .bind(userId)
    .first<{ plan_json: string; version: number }>();
  if (!row) return { plan: null, version: 0 };
  return { plan: JSON.parse(row.plan_json) as Plan, version: row.version };
}

export interface ChangeRecord {
  source: 'ai' | 'app';
  clientName: string | null;
  summary: string;
  before: Plan | null;
  rationale: string | null;
}

/** `PlanChange` as the app reads it (lib/domain/models/models.dart `PlanChange.fromJson`). */
export interface PlanChangeDto {
  id: string;
  source: 'ai' | 'app';
  clientName: string;
  summary: string;
  rationale: string | null;
  before: Plan | null;
  after: Plan;
  version: number;
  createdAt: string;
  undoneAt: string | null;
}

interface ChangeRow {
  id: string;
  version: number;
  source: 'ai' | 'app';
  client_name: string | null;
  summary: string;
  before_json: string | null;
  after_json: string;
  rationale: string | null;
  created_at: string;
  undone_at: string | null;
}

function toChangeDto(row: ChangeRow): PlanChangeDto {
  return {
    id: row.id,
    source: row.source,
    clientName: row.client_name ?? '',
    summary: row.summary,
    rationale: row.rationale,
    before: row.before_json ? (JSON.parse(row.before_json) as Plan) : null,
    after: JSON.parse(row.after_json) as Plan,
    version: row.version,
    createdAt: row.created_at,
    undoneAt: row.undone_at,
  };
}

// D1 has no interactive transactions, so writes are a batch (one transaction)
// whose follow-up statements are guarded by `changes() = 1`: they only take
// effect when the preceding statement touched exactly one row.

function planWriteStatement(db: D1Database, userId: string, baseVersion: number, planJson: string, ts: string) {
  return baseVersion === 0
    ? db
        .prepare(
          'INSERT INTO plans (user_id, plan_json, version, updated_at) VALUES (?, ?, 1, ?) ON CONFLICT(user_id) DO NOTHING',
        )
        .bind(userId, planJson, ts)
    : db
        .prepare('UPDATE plans SET plan_json = ?, version = ?, updated_at = ? WHERE user_id = ? AND version = ?')
        .bind(planJson, baseVersion + 1, ts, userId, baseVersion);
}

function changeInsertStatement(
  db: D1Database,
  userId: string,
  version: number,
  change: ChangeRecord,
  afterJson: string,
  ts: string,
) {
  return db
    .prepare(
      `INSERT INTO plan_changes
         (id, user_id, version, source, client_name, summary, before_json, after_json, rationale, created_at)
       SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ? WHERE changes() = 1`,
    )
    .bind(
      crypto.randomUUID(),
      userId,
      version,
      change.source,
      change.clientName,
      change.summary,
      change.before ? JSON.stringify(change.before) : null,
      afterJson,
      change.rationale,
      ts,
    );
}

/** Number of `plan_changes` rows kept per user (matches the cap on GET /v1/changes). */
export const MAX_CHANGE_HISTORY = 50;

/** Prunes old history. Must follow a statement guarded by `changes() = 1`: runs only if that one succeeded. */
function pruneChangesStatement(db: D1Database, userId: string) {
  return db
    .prepare(
      `DELETE FROM plan_changes WHERE user_id = ? AND changes() = 1 AND id NOT IN (
         SELECT id FROM plan_changes WHERE user_id = ? ORDER BY version DESC, created_at DESC LIMIT ?)`,
    )
    .bind(userId, userId, MAX_CHANGE_HISTORY);
}

/**
 * Writes `plan` as version `baseVersion + 1` only if the stored version is
 * still `baseVersion`, recording `change` in the same transaction.
 * Returns the new version, or null when another write got there first.
 */
export async function writePlan(
  db: D1Database,
  userId: string,
  baseVersion: number,
  plan: Plan,
  change: ChangeRecord,
): Promise<number | null> {
  const ts = now();
  const planJson = JSON.stringify(plan);
  const version = baseVersion + 1;
  const [written] = await db.batch([
    planWriteStatement(db, userId, baseVersion, planJson, ts),
    changeInsertStatement(db, userId, version, change, planJson, ts),
    pruneChangesStatement(db, userId),
  ]);
  return written.meta.changes === 1 ? version : null;
}

export async function getPlanAndAiChanges(
  db: D1Database,
  userId: string,
  sinceVersion: number,
  limit: number,
): Promise<StoredPlan & { changes: PlanChangeDto[] }> {
  // One batch = one snapshot, so the version always matches the changes returned.
  const [planRes, changesRes] = await db.batch([
    db.prepare('SELECT plan_json, version FROM plans WHERE user_id = ?').bind(userId),
    db
      .prepare(
        `SELECT * FROM plan_changes WHERE user_id = ? AND source = 'ai' AND version > ?
         ORDER BY version DESC LIMIT ?`,
      )
      .bind(userId, sinceVersion, limit),
  ]);
  const row = (planRes.results as Array<{ plan_json: string; version: number }>)[0];
  return {
    plan: row ? (JSON.parse(row.plan_json) as Plan) : null,
    version: row ? row.version : 0,
    changes: (changesRes.results as ChangeRow[]).map(toChangeDto).reverse(),
  };
}

export async function getChange(db: D1Database, userId: string, changeId: string): Promise<PlanChangeDto | null> {
  const row = await db
    .prepare('SELECT * FROM plan_changes WHERE user_id = ? AND id = ?')
    .bind(userId, changeId)
    .first<ChangeRow>();
  return row ? toChangeDto(row) : null;
}

/**
 * Restores `change.before` as a new version, provided `change` produced the
 * current version. Marks the change undone and records the undo itself as an
 * 'app' change. Returns the new version, or null if a later version exists.
 */
export async function undoChange(db: D1Database, userId: string, change: PlanChangeDto & { before: Plan }) {
  const ts = now();
  const planJson = JSON.stringify(change.before);
  const record: ChangeRecord = {
    source: 'app',
    clientName: null,
    summary: `Undo: ${change.summary}`,
    before: change.after,
    rationale: null,
  };
  const [written] = await db.batch([
    planWriteStatement(db, userId, change.version, planJson, ts),
    changeInsertStatement(db, userId, change.version + 1, record, planJson, ts),
    db
      .prepare('UPDATE plan_changes SET undone_at = ? WHERE id = ? AND user_id = ? AND changes() = 1')
      .bind(ts, change.id, userId),
    pruneChangesStatement(db, userId),
  ]);
  return written.meta.changes === 1 ? change.version + 1 : null;
}

// ---- sessions ----

export async function upsertSession(db: D1Database, userId: string, log: WorkoutSessionLog): Promise<void> {
  await db
    .prepare(
      `INSERT INTO sessions (id, user_id, workout_key, started_at, ended_at, session_json)
       VALUES (?, ?, ?, ?, ?, ?)
       ON CONFLICT(user_id, id) DO UPDATE SET
         workout_key = excluded.workout_key,
         started_at = excluded.started_at,
         ended_at = excluded.ended_at,
         session_json = excluded.session_json`,
    )
    .bind(
      log.id,
      userId,
      log.workoutKey,
      new Date(log.startTime).toISOString(),
      new Date(log.endTime).toISOString(),
      JSON.stringify(log),
    )
    .run();
}

export async function listSessions(db: D1Database, userId: string, limit: number): Promise<WorkoutSessionLog[]> {
  const { results } = await db
    .prepare('SELECT session_json FROM sessions WHERE user_id = ? ORDER BY ended_at DESC, id LIMIT ?')
    .bind(userId, limit)
    .all<{ session_json: string }>();
  return results.map((r) => JSON.parse(r.session_json) as WorkoutSessionLog);
}
