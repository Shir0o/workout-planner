// Abuse protection: Cloudflare Workers rate-limit bindings behind a small
// interface so tests can inject a fake. All limiters use a 60 s period (see
// wrangler.jsonc), so that is also what Retry-After reports. A missing binding
// disables that limit (local dev, tests that do not care).

import { HttpError } from './http.js';
import type { Env } from './models.js';

/** Structural subset of the Workers `RateLimit` binding. */
export interface Limiter {
  limit(options: { key: string }): Promise<{ success: boolean }>;
}

export const RATE_LIMIT_PERIOD_SECONDS = 60;

export function tooManyRequests(what: string): HttpError {
  return new HttpError(
    429,
    `Too many requests: ${what}. Try again shortly.`,
    { retryAfterSeconds: RATE_LIMIT_PERIOD_SECONDS },
    { 'Retry-After': String(RATE_LIMIT_PERIOD_SECONDS) },
  );
}

async function enforce(limiter: Limiter | undefined, key: string | null, what: string): Promise<void> {
  if (!limiter || key === null) return;
  const { success } = await limiter.limit({ key });
  if (!success) throw tooManyRequests(what);
}

/** Client IP as set by Cloudflare, or null when absent (never share one bucket for "unknown"). */
export function clientIp(request: Request): string | null {
  return request.headers.get('CF-Connecting-IP')?.trim() || null;
}

export function limitRegister(request: Request, env: Env): Promise<void> {
  const ip = clientIp(request);
  return enforce(env.REGISTER_LIMITER, ip && `register:${ip}`, 'registration rate limit exceeded');
}

/** Per-IP MCP limit; runs before authentication so bad tokens cannot hammer D1. */
export function limitMcpIp(request: Request, env: Env): Promise<void> {
  const ip = clientIp(request);
  return enforce(env.MCP_IP_LIMITER, ip && `mcp-ip:${ip}`, 'rate limit exceeded for this IP address');
}

/** Per-token MCP limit; runs after authentication, keyed by the token id (never the secret). */
export function limitMcpToken(tokenId: string, env: Env): Promise<void> {
  return enforce(env.MCP_TOKEN_LIMITER, `mcp-token:${tokenId}`, 'rate limit exceeded for this token');
}
