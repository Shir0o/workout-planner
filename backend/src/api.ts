// App API (docs/spec/MVP.md §4.3), authenticated by a device secret.

import { limitRecover, limitRegister } from './ratelimit.js';
import { applyToolEdit, isToolName } from './apply.js';
import type { ToolName } from './apply.js';
import {
  AI_TOKEN_PREFIX,
  DEVICE_SECRET_PREFIX,
  RECOVERY_CODE_PREFIX,
  authenticateDevice,
  generateSecret,
  sha256Hex,
} from './auth.js';
import { billingConfigured, verifyReceipt } from './billing.js';
import * as db from './db.js';
import { resolveEntitlement, trialAvailable, trialEndsAt } from './entitlements.js';
import { HttpError, decodePathSegment, json, noContent, readJson } from './http.js';
import type { Env } from './models.js';
import { MCP_PATH, revokeOAuthGrants } from './oauth.js';
import { toTemplate } from './plan.js';
import {
  CreateTokenBodySchema,
  PatchTokenBodySchema,
  PutPlanBodySchema,
  ReceiptBodySchema,
  RecoverBodySchema,
  WorkoutSessionLogSchema,
} from './schemas.js';

const MAX_CHANGES = 50;

export async function handleApi(request: Request, env: Env, path: string): Promise<Response> {
  const method = request.method;

  if (path === '/v1/register') {
    if (method !== 'POST') throw methodNotAllowed('POST');
    await limitRegister(request, env);
    return register(env);
  }

  // Unauthenticated on purpose: the recovery code is the credential.
  if (path === '/v1/account/recover') {
    if (method !== 'POST') throw methodNotAllowed('POST');
    await limitRecover(request, env);
    return recoverDevice(request, env);
  }

  const { userId } = await authenticateDevice(request, env.DB);
  const segments = path.split('/').filter(Boolean).slice(1); // drop "v1"

  switch (segments[0]) {
    case 'plan':
      if (segments.length !== 1) break;
      if (method === 'GET') return json(await db.getPlan(env.DB, userId));
      if (method === 'PUT') return putPlan(request, env, userId);
      throw methodNotAllowed('GET, PUT');

    case 'sessions':
      if (segments.length === 1) {
        if (method === 'GET') return listSessions(request, env, userId);
        if (method !== 'POST') throw methodNotAllowed('GET, POST');
        await db.upsertSession(env.DB, userId, await readJson(request, WorkoutSessionLogSchema));
        return json({});
      }
      if (segments.length === 2) {
        if (method !== 'DELETE') throw methodNotAllowed('DELETE');
        await db.deleteSession(env.DB, userId, decodePathSegment(segments[1]));
        return noContent();
      }
      break;

    case 'changes':
      if (segments.length === 1) {
        if (method !== 'GET') throw methodNotAllowed('GET');
        return getChanges(request, env, userId);
      }
      if (segments.length === 3 && segments[2] === 'undo') {
        if (method !== 'POST') throw methodNotAllowed('POST');
        return undo(env, userId, decodePathSegment(segments[1]));
      }
      break;

    case 'tokens':
      if (segments.length === 1) {
        if (method === 'GET') return json(await db.listTokens(env.DB, userId));
        if (method === 'POST') return createToken(request, env, userId);
        if (method === 'DELETE') {
          await db.revokeTokens(env.DB, userId);
          await revokeOAuthGrants(request, env, userId);
          return noContent();
        }
        throw methodNotAllowed('GET, POST, DELETE');
      }
      if (segments.length === 2) {
        const tokenId = decodePathSegment(segments[1]);
        if (method === 'PATCH') return patchToken(request, env, userId, tokenId);
        if (method === 'DELETE') return deleteToken(request, env, userId, tokenId);
        throw methodNotAllowed('PATCH, DELETE');
      }
      break;

    case 'entitlement':
      if (segments.length === 1) {
        if (method !== 'GET') throw methodNotAllowed('GET');
        return json(await entitlementBody(env, userId));
      }
      if (segments.length === 2 && segments[1] === 'trial') {
        if (method !== 'POST') throw methodNotAllowed('POST');
        return startTrial(env, userId);
      }
      if (segments.length === 2 && segments[1] === 'verify') {
        if (method !== 'POST') throw methodNotAllowed('POST');
        return verifyPurchase(request, env, userId);
      }
      break;

    case 'held-edits':
      if (segments.length === 1) {
        if (method !== 'GET') throw methodNotAllowed('GET');
        return json({ edits: await db.listHeldEdits(env.DB, userId) });
      }
      if (segments.length === 3 && segments[2] === 'apply') {
        if (method !== 'POST') throw methodNotAllowed('POST');
        return applyHeldEdit(env, userId, decodePathSegment(segments[1]));
      }
      if (segments.length === 2) {
        if (method !== 'DELETE') throw methodNotAllowed('DELETE');
        return dismissHeldEdit(env, userId, decodePathSegment(segments[1]));
      }
      break;

    case 'account':
      if (segments.length === 1) {
        if (method !== 'DELETE') throw methodNotAllowed('DELETE');
        await db.deleteUser(env.DB, userId);
        await revokeOAuthGrants(request, env, userId);
        return noContent();
      }
      if (segments.length === 2 && segments[1] === 'recovery') {
        if (method !== 'POST') throw methodNotAllowed('POST');
        return createRecoveryCode(env, userId);
      }
      break;
  }
  throw new HttpError(404, 'Not found');
}

function methodNotAllowed(allow: string): HttpError {
  return new HttpError(405, 'Method not allowed', {}, { Allow: allow });
}

async function register(env: Env): Promise<Response> {
  const userId = crypto.randomUUID();
  const deviceSecret = generateSecret(DEVICE_SECRET_PREFIX);
  await db.createUser(env.DB, userId, await sha256Hex(deviceSecret));
  return json({ userId, deviceSecret }, 201);
}

async function putPlan(request: Request, env: Env, userId: string): Promise<Response> {
  const { plan, baseVersion } = await readJson(request, PutPlanBodySchema);
  const current = await db.getPlan(env.DB, userId);
  if (baseVersion === current.version) {
    const version = await db.writePlan(env.DB, userId, baseVersion, toTemplate(plan), {
      source: 'app',
      clientName: null,
      summary: 'Edited in the app',
      before: current.plan,
      rationale: null,
    });
    if (version !== null) return json({ version });
  }
  // Stale base, or another write landed between the read and the write.
  const latest = await db.getPlan(env.DB, userId);
  throw new HttpError(409, 'Plan has changed on the server', { plan: latest.plan, version: latest.version });
}

async function listSessions(request: Request, env: Env, userId: string): Promise<Response> {
  const raw = new URL(request.url).searchParams.get('limit') ?? '200';
  if (!/^\d+$/.test(raw) || Number(raw) < 1 || Number(raw) > 500) {
    throw new HttpError(400, 'limit must be between 1 and 500');
  }
  return json({ sessions: await db.listSessions(env.DB, userId, Number(raw)) });
}

async function getChanges(request: Request, env: Env, userId: string): Promise<Response> {
  const raw = new URL(request.url).searchParams.get('sinceVersion') ?? '0';
  if (!/^\d+$/.test(raw)) throw new HttpError(400, 'sinceVersion must be a non-negative integer');
  const { plan, version, changes } = await db.getPlanAndAiChanges(env.DB, userId, Number(raw), MAX_CHANGES);
  return json({ version, plan, changes });
}

async function undo(env: Env, userId: string, changeId: string): Promise<Response> {
  const change = await db.getChange(env.DB, userId, changeId);
  if (!change) throw new HttpError(404, 'Change not found');
  if (!change.before) throw new HttpError(400, 'This change created the first plan; there is no earlier plan to restore');
  const version = await db.undoChange(env.DB, userId, { ...change, before: change.before });
  const latest = await db.getPlan(env.DB, userId);
  if (version === null) {
    throw new HttpError(409, 'A later version of the plan exists; undo only applies to the latest change', {
      plan: latest.plan,
      version: latest.version,
    });
  }
  return json({ version, plan: latest.plan });
}

async function createToken(request: Request, env: Env, userId: string): Promise<Response> {
  const { clientName, scopes } = await readJson(request, CreateTokenBodySchema);
  const id = crypto.randomUUID();
  const token = generateSecret(AI_TOKEN_PREFIX);
  await db.insertToken(env.DB, { id, tokenHash: await sha256Hex(token), userId, clientName, scopes });
  // connectorUrl carries no secret: AI apps add it and sign in with OAuth. mcpUrl is
  // the connection URL the user pastes on that sign-in page, so it always carries the
  // token. MCP_LEGACY_TOKEN_URLS only decides whether /mcp/<token> is also accepted as
  // an MCP endpoint, never what is handed out here.
  const connectorUrl = `${new URL(request.url).origin}${MCP_PATH}`;
  const mcpUrl = `${connectorUrl}/${token}`;
  return json({ id, token, mcpUrl, connectorUrl }, 201);
}

async function patchToken(request: Request, env: Env, userId: string, tokenId: string): Promise<Response> {
  const { scopes } = await readJson(request, PatchTokenBodySchema);
  const existing = await db.getToken(env.DB, userId, tokenId);
  if (!existing) throw new HttpError(404, 'Token not found');
  if (existing.revoked) throw new HttpError(403, 'Token is revoked');
  await db.updateTokenScopes(env.DB, userId, tokenId, scopes);
  return json({ ...existing, scopes });
}

async function deleteToken(request: Request, env: Env, userId: string, tokenId: string): Promise<Response> {
  if (!(await db.getToken(env.DB, userId, tokenId))) throw new HttpError(404, 'Token not found');
  await db.revokeTokens(env.DB, userId, tokenId);
  await revokeOAuthGrants(request, env, userId, tokenId);
  return noContent();
}

// ---- entitlement ----

async function entitlementBody(env: Env, userId: string) {
  const row = await db.getEntitlementRow(env.DB, userId);
  return { ...resolveEntitlement(row), trialAvailable: trialAvailable(row) };
}

/** Throws 402 unless the account has Pro or an active trial. */
async function requireWrite(env: Env, userId: string): Promise<void> {
  const entitlement = resolveEntitlement(await db.getEntitlementRow(env.DB, userId));
  if (!entitlement.canWrite) {
    throw new HttpError(402, 'Editing plans needs Forma Pro', { code: 'pro_required' });
  }
}

async function startTrial(env: Env, userId: string): Promise<Response> {
  const row = await db.getEntitlementRow(env.DB, userId);
  if (!trialAvailable(row)) throw new HttpError(409, 'This account has already used its free trial');
  const { startedAt, endsAt } = trialEndsAt(new Date());
  const started = await db.startTrial(env.DB, userId, startedAt, endsAt);
  if (!started) throw new HttpError(409, 'This account has already used its free trial');
  return json(await entitlementBody(env, userId), 201);
}

async function verifyPurchase(request: Request, env: Env, userId: string): Promise<Response> {
  const body = await readJson(request, ReceiptBodySchema);
  if (!billingConfigured(env)) {
    throw new HttpError(503, 'Billing is not configured on this server', { code: 'billing_not_configured' });
  }
  const result = await verifyReceipt(env, body);
  if (!result.valid || !result.expiresAt) {
    throw new HttpError(400, result.reason ?? 'This purchase could not be verified', { code: 'receipt_invalid' });
  }
  await db.grantPro(env.DB, userId, result.expiresAt, 'store');
  return json(await entitlementBody(env, userId));
}

// ---- held edits ----

async function applyHeldEdit(env: Env, userId: string, editId: string): Promise<Response> {
  await requireWrite(env, userId);
  const edit = await db.getHeldEdit(env.DB, userId, editId);
  if (!edit) throw new HttpError(404, 'Held edit not found');
  if (!isToolName(edit.tool)) {
    throw new HttpError(400, 'This held edit used a tool that no longer exists');
  }
  const outcome = await applyToolEdit(env.DB, {
    userId,
    clientName: edit.clientName,
    tool: edit.tool as ToolName,
    input: edit.input,
    rationale: edit.rationale,
  });
  if (!outcome.ok) throw new HttpError(400, outcome.error);
  await db.markHeldEditApplied(env.DB, userId, editId);
  const latest = await db.getPlan(env.DB, userId);
  return json({ version: outcome.version, summary: outcome.summary, plan: latest.plan });
}

async function dismissHeldEdit(env: Env, userId: string, editId: string): Promise<Response> {
  if (!(await db.dismissHeldEdit(env.DB, userId, editId))) throw new HttpError(404, 'Held edit not found');
  return noContent();
}

// ---- account recovery ----

async function createRecoveryCode(env: Env, userId: string): Promise<Response> {
  const code = generateSecret(RECOVERY_CODE_PREFIX);
  await db.resetRecoveryCode(env.DB, userId, await sha256Hex(code));
  return json({ code }, 201);
}

/** Exchanges a recovery code for a fresh device secret on a new device. */
async function recoverDevice(request: Request, env: Env): Promise<Response> {
  const { code } = await readJson(request, RecoverBodySchema);
  if (!code.startsWith(RECOVERY_CODE_PREFIX)) throw new HttpError(401, 'Invalid recovery code');
  const userId = await db.findRecoveryUser(env.DB, await sha256Hex(code));
  if (!userId) throw new HttpError(401, 'Invalid recovery code');
  const deviceSecret = generateSecret(DEVICE_SECRET_PREFIX);
  await db.attachDevice(env.DB, userId, await sha256Hex(deviceSecret));
  return json({ userId, deviceSecret }, 201);
}
