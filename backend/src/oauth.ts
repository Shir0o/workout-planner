// OAuth 2.1 for the MCP endpoint (docs/spec/MVP.md D1, issue #33), built on
// @cloudflare/workers-oauth-provider: RFC 8414/9728 discovery, RFC 7591 dynamic
// client registration, S256 PKCE, token and refresh endpoints, all stored in the
// OAUTH_KV namespace. Only the consent page (authorize.ts) is ours.
//
// A grant is linked to one existing AI connection (an `api_tokens` row the user
// created in the app) by id, never by its secret. Every MCP request re-reads that
// row, so revoking or narrowing the connection in Settings → Connect AI applies
// to OAuth clients immediately.

import {
  OAuthError,
  OAuthProvider,
  getOAuthApi,
  type OAuthHelpers,
  type OAuthProviderOptions,
  type OAuthResourceContext,
  type TokenExchangeCallbackOptions,
} from '@cloudflare/workers-oauth-provider';
import { OAUTH_SCOPES, authenticateOAuthGrant, type OAuthGrantProps } from './auth.js';
import { handleAuthorize } from './authorize.js';
import { findAiTokenById } from './db.js';
import { HttpError, errorResponse } from './http.js';
import { handleMcp } from './mcp.js';
import type { AiTokenContext, Env } from './models.js';
import { limitConsentPost, limitOAuthIp, limitOAuthRegister } from './ratelimit.js';

export const AUTHORIZE_PATH = '/oauth/authorize';
export const TOKEN_PATH = '/oauth/token';
export const REGISTER_PATH = '/oauth/register';
export const MCP_PATH = '/mcp';

const ACCESS_TOKEN_TTL = 60 * 60; // 1 hour
// A grant (its refresh token) expires after 14 days without a refresh: a new grant
// gets 14 days, and each refresh moves the expiry to 14 days after it.
//
// Why 14 and not 30: refresh tokens rotate, but the library (1.4.x) keeps accepting
// the previous refresh token until the new one is used and does not treat reuse as
// replay (it neither refuses it nor revokes the grant). So a copied refresh token
// stays usable for as long as the grant is alive. The idle limit bounds that for a
// token copied from a client that is no longer in use; someone who talks to their AI
// about training every week or two stays signed in. The real kill switch is Revoke in
// Settings → Connect AI: every MCP request and every refresh re-checks the connection
// in D1, so access ends on the next request.
const REFRESH_TOKEN_TTL = 14 * 24 * 60 * 60;
const REFRESH_TOKEN_IDLE_TTL = REFRESH_TOKEN_TTL;

/** Paths served by the OAuth provider (the legacy MCP routes are matched before these). */
export function isOAuthPath(path: string): boolean {
  return (
    path === MCP_PATH ||
    path === AUTHORIZE_PATH ||
    path === TOKEN_PATH ||
    path === REGISTER_PATH ||
    path === '/.well-known/oauth-authorization-server' ||
    path === '/.well-known/oauth-protected-resource' ||
    path.startsWith('/.well-known/oauth-protected-resource/')
  );
}

/** MCP requests that carry an OAuth access token; the provider has already validated it. */
const mcpApiHandler = {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    // OAuthProvider sets these from the validated token record.
    const { props, auth } = ctx as OAuthResourceContext<OAuthGrantProps>;
    try {
      return await handleMcp(request, env, (db): Promise<AiTokenContext> =>
        authenticateOAuthGrant(props, auth.scope, db, resourceMetadataUrl(request)),
      );
    } catch (err) {
      if (err instanceof HttpError) return errorResponse(err);
      throw err;
    }
  },
};

/** The only page the provider hands to us: everything else on an OAuth path is its own. */
const defaultHandler = {
  async fetch(request: Request, env: Env): Promise<Response> {
    const path = new URL(request.url).pathname;
    // OAuthProvider puts its helpers on (our per-request copy of) env before calling us.
    const oauth = (env as Env & { OAUTH_PROVIDER: OAuthHelpers }).OAUTH_PROVIDER;
    if (path === AUTHORIZE_PATH) return handleAuthorize(request, env, oauth);
    return errorResponse(new HttpError(404, 'Not found'));
  },
};

/**
 * Refuses to issue tokens (first exchange or refresh) for a grant whose connection
 * was revoked or deleted. `invalid_grant` also makes the library revoke the grant.
 */
async function checkConnectionStillActive({ props, env }: TokenExchangeCallbackOptions<Env>): Promise<void> {
  const { userId, tokenId } = (props ?? {}) as Partial<OAuthGrantProps>;
  const row = tokenId ? await findAiTokenById(env.DB, tokenId) : null;
  if (!row || row.userId !== userId || row.revokedAt) {
    throw new OAuthError('invalid_grant', {
      description: 'This connection was revoked in the Forma app. Connect again to continue.',
    });
  }
}

function providerOptions(origin: string): OAuthProviderOptions<Env> {
  return {
    apiRoute: MCP_PATH,
    apiHandler: mcpApiHandler,
    defaultHandler,
    authorizeEndpoint: AUTHORIZE_PATH,
    tokenEndpoint: TOKEN_PATH,
    clientRegistrationEndpoint: REGISTER_PATH,
    scopesSupported: OAUTH_SCOPES,
    // No requiredScopes: the consent page and the connection's setting in the app
    // decide what a client gets, so clients need not request scopes up front.
    resourceMetadata: {
      resource: `${origin}${MCP_PATH}`,
      resource_name: 'Forma workout planner',
    },
    accessTokenTTL: ACCESS_TOKEN_TTL,
    refreshTokenTTL: REFRESH_TOKEN_TTL,
    refreshTokenIdleTTL: REFRESH_TOKEN_IDLE_TTL,
    tokenExchangeCallback: checkConnectionStillActive,
    // Never log token material: the default handler logs descriptions only.
    onError: ({ status, code, internal }) => {
      console.warn(`OAuth error response: ${status} ${code} (${internal.category}/${internal.reason})`);
    },
  };
}

// One provider per origin (workers.dev and a custom domain are separate issuers and
// resources). Bounded so a misrouted host cannot grow it without limit.
const providers = new Map<string, OAuthProvider<Env>>();
const MAX_PROVIDERS = 8;

function providerFor(origin: string): OAuthProvider<Env> {
  let provider = providers.get(origin);
  if (!provider) {
    try {
      provider = new OAuthProvider<Env>(providerOptions(origin));
    } catch (err) {
      // e.g. plain http on a non-loopback host (an emulator's 10.0.2.2): OAuth needs https.
      console.warn(`OAuth unavailable on ${origin}: ${err instanceof Error ? err.message : String(err)}`);
      throw new HttpError(404, 'OAuth sign-in is only available over https');
    }
    if (providers.size >= MAX_PROVIDERS) providers.clear();
    providers.set(origin, provider);
  }
  return provider;
}

function requireKv(env: Env): asserts env is Env & { OAUTH_KV: KVNamespace } {
  if (!env.OAUTH_KV) throw new HttpError(500, 'Server misconfigured: OAuth storage binding missing');
}

/**
 * Per-IP limits for the OAuth endpoints, applied before the library (KV) or the
 * consent page (D1) does any work. `/mcp` has its own (limitMcpIp, in index.ts);
 * discovery documents are static and not limited.
 */
export function limitOAuthRequest(request: Request, env: Env, path: string): Promise<void> {
  if (path === REGISTER_PATH) return limitOAuthRegister(request, env);
  if (path === AUTHORIZE_PATH && request.method === 'POST') return limitConsentPost(request, env);
  if (path === AUTHORIZE_PATH || path === TOKEN_PATH) return limitOAuthIp(request, env);
  return Promise.resolve();
}

/** Serves discovery, registration, token, authorize and OAuth-protected `/mcp`. */
export function handleOAuth(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
  requireKv(env);
  const provider = providerFor(new URL(request.url).origin);
  // The provider stores its helpers on env (env.OAUTH_PROVIDER); give it a per-request
  // copy so helpers built for one origin are never reused for another.
  return provider.fetch(request, { ...env }, ctx);
}

/** RFC 9728 metadata URL for this server's MCP resource, as advertised in 401 challenges. */
export function resourceMetadataUrl(request: Request): string {
  return `${new URL(request.url).origin}/.well-known/oauth-protected-resource${MCP_PATH}`;
}

/**
 * Removes OAuth grants (and their tokens) from KV: all of a user's, or those linked
 * to one connection. Access already ends at the D1 check on every request; this
 * keeps KV from holding grants for revoked connections or deleted accounts.
 */
export async function revokeOAuthGrants(
  request: Request,
  env: Env,
  userId: string,
  tokenId?: string,
): Promise<void> {
  if (!env.OAUTH_KV) return;
  // Listing and revoking only touch KV, so any valid resource will do when this
  // origin cannot host OAuth itself (plain http on a LAN address in development).
  let helpers;
  try {
    helpers = getOAuthApi(providerOptions(new URL(request.url).origin), env);
  } catch {
    helpers = getOAuthApi(providerOptions('http://localhost'), env);
  }
  try {
    let cursor: string | undefined;
    do {
      const page = await helpers.listUserGrants(userId, { cursor });
      const matching = page.items.filter(
        (g) => !tokenId || (g.metadata as { tokenId?: string } | null)?.tokenId === tokenId,
      );
      await Promise.all(matching.map((g) => helpers.revokeGrant(g.id, userId)));
      cursor = page.cursor;
    } while (cursor);
  } catch (err) {
    // Best effort on purpose: the D1 change that called this already ended access
    // (every OAuth request and refresh re-checks the connection), and failing the
    // app's revoke or delete-account call here would only make it retry.
    console.warn(`Could not remove OAuth grants from KV: ${err instanceof Error ? err.message : String(err)}`);
  }
}
