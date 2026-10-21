// App API (docs/spec/MVP.md §4.3), authenticated by a device secret.

import { AI_TOKEN_PREFIX, DEVICE_SECRET_PREFIX, authenticateDevice, generateSecret, sha256Hex } from './auth.js';
import * as db from './db.js';
import { HttpError, decodePathSegment, json, noContent, readJson } from './http.js';
import type { Env } from './models.js';
import { toTemplate } from './plan.js';
import {
  CreateTokenBodySchema,
  PatchTokenBodySchema,
  PutPlanBodySchema,
  WorkoutSessionLogSchema,
} from './schemas.js';

const MAX_CHANGES = 50;

export async function handleApi(request: Request, env: Env, path: string): Promise<Response> {
  const method = request.method;

  if (path === '/v1/register') {
    if (method !== 'POST') throw methodNotAllowed('POST');
    return register(env);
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
      if (segments.length !== 1) break;
      if (method !== 'POST') throw methodNotAllowed('POST');
      await db.upsertSession(env.DB, userId, await readJson(request, WorkoutSessionLogSchema));
      return json({});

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
          return noContent();
        }
        throw methodNotAllowed('GET, POST, DELETE');
      }
      if (segments.length === 2) {
        const tokenId = decodePathSegment(segments[1]);
        if (method === 'PATCH') return patchToken(request, env, userId, tokenId);
        if (method === 'DELETE') return deleteToken(env, userId, tokenId);
        throw methodNotAllowed('PATCH, DELETE');
      }
      break;

    case 'account':
      if (segments.length !== 1) break;
      if (method !== 'DELETE') throw methodNotAllowed('DELETE');
      await db.deleteUser(env.DB, userId);
      return noContent();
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

async function getChanges(request: Request, env: Env, userId: string): Promise<Response> {
  const raw = new URL(request.url).searchParams.get('sinceVersion') ?? '0';
  if (!/^\d+$/.test(raw)) throw new HttpError(400, 'sinceVersion must be a non-negative integer');
  const [{ plan, version }, changes] = await Promise.all([
    db.getPlan(env.DB, userId),
    db.listAiChanges(env.DB, userId, Number(raw), MAX_CHANGES),
  ]);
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
  const mcpUrl = `${new URL(request.url).origin}/mcp/${token}`;
  return json({ id, token, mcpUrl }, 201);
}

async function patchToken(request: Request, env: Env, userId: string, tokenId: string): Promise<Response> {
  const { scopes } = await readJson(request, PatchTokenBodySchema);
  const existing = await db.getToken(env.DB, userId, tokenId);
  if (!existing) throw new HttpError(404, 'Token not found');
  if (existing.revoked) throw new HttpError(403, 'Token is revoked');
  await db.updateTokenScopes(env.DB, userId, tokenId, scopes);
  return json({ ...existing, scopes });
}

async function deleteToken(env: Env, userId: string, tokenId: string): Promise<Response> {
  if (!(await db.getToken(env.DB, userId, tokenId))) throw new HttpError(404, 'Token not found');
  await db.revokeTokens(env.DB, userId, tokenId);
  return noContent();
}
