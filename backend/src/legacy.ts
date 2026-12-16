// Deprecated `/mcp/<token>` connection URLs (docs/spec/MVP.md D1). The secret sits
// in the path, where request logs, proxies and browser history keep it, so new
// connections use OAuth (oauth.ts). These URLs keep working for existing
// connections while MCP_LEGACY_TOKEN_URLS is on (the default). Never log the
// path or the token.

import { authenticateAiToken } from './auth.js';
import { HttpError, decodePathSegment } from './http.js';
import { handleMcp } from './mcp.js';
import type { Env } from './models.js';
import { MCP_PATH } from './oauth.js';

/** `MCP_LEGACY_TOKEN_URLS`: on unless explicitly turned off. */
export function legacyTokenUrlsEnabled(env: Env): boolean {
  const value = env.MCP_LEGACY_TOKEN_URLS?.trim().toLowerCase();
  return !(value === 'false' || value === '0' || value === 'off');
}

export async function handleTokenUrl(request: Request, env: Env, segment: string): Promise<Response> {
  const connectorUrl = `${new URL(request.url).origin}${MCP_PATH}`;
  if (!legacyTokenUrlsEnabled(env)) {
    // Checked before reading the token: a retired URL is never authenticated.
    throw new HttpError(
      410,
      `Connection URLs that contain a token are no longer supported. Add ${connectorUrl} as the connector URL and sign in when your AI app asks.`,
    );
  }
  const token = decodePathSegment(segment);
  return handleMcp(request, env, async (db) => {
    const auth = await authenticateAiToken(token, db);
    console.warn(
      `Deprecated MCP token URL used by connection ${auth.tokenId}; reconnect it with ${connectorUrl} and OAuth sign-in.`,
    );
    return auth;
  });
}
