import { handleApi } from './api.js';
import { AI_TOKEN_PREFIX, authenticateAiToken } from './auth.js';
import { authorizeErrorPage } from './authorize.js';
import { HttpError, bearerToken, errorResponse, json, preflight, withCors } from './http.js';
import { handleTokenUrl } from './legacy.js';
import { handleMcp } from './mcp.js';
import type { Env } from './models.js';
import { AUTHORIZE_PATH, MCP_PATH, handleOAuth, isOAuthPath, limitOAuthRequest } from './oauth.js';
import { limitMcpIp } from './ratelimit.js';

export default {
  async fetch(request: Request, env: Env, ctx?: ExecutionContext): Promise<Response> {
    const res = await route(request, env, ctx ?? detachedContext());
    // The consent page is a top-level page, not an API: no CORS for it.
    return new URL(request.url).pathname === AUTHORIZE_PATH ? res : withCors(res);
  },
} satisfies ExportedHandler<Env>;

async function route(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
  const path = new URL(request.url).pathname.replace(/\/+$/, '') || '/';
  if (request.method === 'OPTIONS') return preflight();
  if (path === '/' || path === '/health') {
    return json({ status: 'ok', service: 'workout-planner-api' });
  }
  try {
    // Fail closed: without the database nothing can be authenticated.
    if (!env.DB) throw new HttpError(500, 'Server misconfigured: database binding missing');
    if (path === '/v1' || path.startsWith('/v1/')) return await handleApi(request, env, path);
    // Per-IP limits come before any credential is looked up, in D1 or (for OAuth
    // tokens, codes and clients) in the OAuth library's KV, so floods of bad
    // tokens cost neither.
    if (path === MCP_PATH || path.startsWith(`${MCP_PATH}/`)) await limitMcpIp(request, env);
    const mcpToken = path.match(/^\/mcp\/([^/]+)$/);
    if (mcpToken) return await handleTokenUrl(request, env, mcpToken[1]);
    // A per-AI token in the Authorization header: not in any URL, so not deprecated.
    const bearer = bearerToken(request);
    if (path === MCP_PATH && bearer?.startsWith(AI_TOKEN_PREFIX)) {
      return await handleMcp(request, env, (db) => authenticateAiToken(bearer, db));
    }
    // Everything else on /mcp, plus discovery, registration, token and consent.
    if (isOAuthPath(path)) {
      await limitOAuthRequest(request, env, path);
      return await handleOAuth(request, env, ctx);
    }
    throw new HttpError(404, 'Not found');
  } catch (err) {
    // The consent page is opened in a browser: show errors there as a page, not JSON.
    if (err instanceof HttpError && path === AUTHORIZE_PATH) return authorizeErrorPage(err);
    if (err instanceof HttpError) return errorResponse(err);
    console.error(err);
    return errorResponse(new HttpError(500, 'Internal error'));
  }
}

/** For callers (tests) that invoke fetch() without an ExecutionContext. */
function detachedContext(): ExecutionContext {
  return { waitUntil() {}, passThroughOnException() {}, props: {} } as unknown as ExecutionContext;
}
