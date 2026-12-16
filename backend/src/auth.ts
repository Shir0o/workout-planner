import { findAiToken, findAiTokenById, findDeviceUser, touchAiToken, touchDevice } from './db.js';
import { HttpError, bearerToken } from './http.js';
import type { AiTokenContext, DeviceContext, Scope } from './models.js';

export const DEVICE_SECRET_PREFIX = 'wpd_';
export const AI_TOKEN_PREFIX = 'wp_';
export const RECOVERY_CODE_PREFIX = 'wpr_';

/** 32 random bytes, base64url without padding, behind a type prefix. */
export function generateSecret(prefix: string): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  const b64 = btoa(String.fromCharCode(...bytes));
  return prefix + b64.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

const unauthorized = (message: string) =>
  new HttpError(401, message, {}, { 'WWW-Authenticate': 'Bearer' });

export async function authenticateDevice(request: Request, db: D1Database): Promise<DeviceContext> {
  const secret = bearerToken(request);
  if (!secret) throw unauthorized('Missing Authorization: Bearer <device secret>');
  if (!secret.startsWith(DEVICE_SECRET_PREFIX)) throw unauthorized('Invalid device secret');
  const hash = await sha256Hex(secret);
  const userId = await findDeviceUser(db, hash);
  if (!userId) throw unauthorized('Invalid device secret');
  await touchDevice(db, hash);
  return { userId };
}

export async function authenticateAiToken(token: string | null, db: D1Database): Promise<AiTokenContext> {
  if (!token) throw unauthorized('Missing token: use /mcp/<token> or Authorization: Bearer <token>');
  if (!token.startsWith(AI_TOKEN_PREFIX)) throw unauthorized('Invalid token');
  const hash = await sha256Hex(token);
  const row = await findAiToken(db, hash);
  if (!row) throw unauthorized('Invalid token');
  if (row.revokedAt) throw new HttpError(403, 'This token has been revoked. Reconnect from the Workout Planner app.');
  await touchAiToken(db, row.id);
  return { userId: row.userId, tokenId: row.id, clientName: row.clientName, scopes: row.scopes };
}

// ---- OAuth (docs/spec/MVP.md D1) ----

/** Everything the OAuth server can grant. `write` implies `read`. */
export const OAUTH_SCOPES: Scope[] = ['read', 'write'];

/** What a grant stores as props (encrypted at rest by the OAuth library): ids only, never a secret. */
export interface OAuthGrantProps {
  userId: string;
  /** The `api_tokens` row (AI connection) this grant acts as. */
  tokenId: string;
}

/**
 * Scopes for a new grant: what the client asked for, or both when it asked for
 * none (the connection's setting in the app is the real limit), `write` implying `read`.
 */
export function grantedScopes(requested: readonly string[]): Scope[] {
  if (requested.length === 0 || requested.includes('write')) return ['read', 'write'];
  return ['read'];
}

/** What an OAuth caller may do: its access token's scopes, capped by the connection's current scopes. */
export function effectiveScopes(tokenScopes: readonly string[], connection: readonly Scope[]): Scope[] {
  const allowed = new Set<string>(tokenScopes.includes('write') ? ['read', 'write'] : tokenScopes);
  return connection.filter((s) => allowed.has(s));
}

/**
 * Resolves a validated OAuth access token to the AI connection it was linked to.
 * A revoked or deleted connection is an invalid token (401 with a Bearer challenge),
 * so MCP clients know to sign in again.
 */
export async function authenticateOAuthGrant(
  props: OAuthGrantProps | undefined,
  tokenScopes: readonly string[],
  db: D1Database,
  resourceMetadataUrl: string,
): Promise<AiTokenContext> {
  const row = props?.tokenId ? await findAiTokenById(db, props.tokenId) : null;
  if (!row || row.userId !== props?.userId || row.revokedAt) {
    const description = 'This connection was revoked in the Forma app. Connect again to continue.';
    throw new HttpError(401, description, {}, {
      'WWW-Authenticate': `Bearer realm="OAuth", error="invalid_token", error_description="${description}", resource_metadata="${resourceMetadataUrl}"`,
    });
  }
  await touchAiToken(db, row.id);
  return {
    userId: row.userId,
    tokenId: row.id,
    clientName: row.clientName,
    scopes: effectiveScopes(tokenScopes, row.scopes),
  };
}
