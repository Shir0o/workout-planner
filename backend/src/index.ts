import { handleApi } from './api.js';
import { HttpError, decodePathSegment, errorResponse, json, preflight, withCors } from './http.js';
import { handleMcp } from './mcp.js';
import type { Env } from './models.js';

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    return withCors(await route(request, env));
  },
} satisfies ExportedHandler<Env>;

async function route(request: Request, env: Env): Promise<Response> {
  const path = new URL(request.url).pathname.replace(/\/+$/, '') || '/';
  if (request.method === 'OPTIONS') return preflight();
  if (path === '/' || path === '/health') {
    return json({ status: 'ok', service: 'workout-planner-api' });
  }
  try {
    // Fail closed: without the database nothing can be authenticated.
    if (!env.DB) throw new HttpError(500, 'Server misconfigured: database binding missing');
    if (path === '/v1' || path.startsWith('/v1/')) return await handleApi(request, env, path);
    if (path === '/mcp') return await handleMcp(request, env, null);
    const mcpToken = path.match(/^\/mcp\/([^/]+)$/);
    if (mcpToken) return await handleMcp(request, env, decodePathSegment(mcpToken[1]));
    throw new HttpError(404, 'Not found');
  } catch (err) {
    if (err instanceof HttpError) return errorResponse(err);
    console.error(err);
    return errorResponse(new HttpError(500, 'Internal error'));
  }
}
