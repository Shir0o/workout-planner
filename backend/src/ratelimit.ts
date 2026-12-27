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

/** Unauthenticated account recovery: brute-forcing recovery codes is held to the registration budget. */
export function limitRecover(request: Request, env: Env): Promise<void> {
  const ip = clientIp(request);
  return enforce(env.REGISTER_LIMITER, ip && `recover:${ip}`, 'too many account recovery attempts from this IP address');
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

// OAuth endpoints (issue #33). Each runs before the OAuth library touches KV, and
// before the consent page looks anything up in D1. They reuse the bindings above
// under their own key prefixes, so OAuth traffic never eats into the MCP or
// device-registration budgets of the same IP.

/** Dynamic client registration: each one stores a client record for 90 days, and an AI app registers once. */
export function limitOAuthRegister(request: Request, env: Env): Promise<void> {
  const ip = clientIp(request);
  return enforce(env.REGISTER_LIMITER, ip && `oauth-register:${ip}`, 'too many app registrations from this IP address');
}

/** Opening the consent page and the token endpoint (code exchange, refresh, revocation). */
export function limitOAuthIp(request: Request, env: Env): Promise<void> {
  const ip = clientIp(request);
  return enforce(env.MCP_IP_LIMITER, ip && `oauth-ip:${ip}`, 'rate limit exceeded for this IP address');
}

/**
 * Consent form posts, the only OAuth request that checks a pasted connection secret
 * against D1: held to the tight registration budget, which a person never reaches.
 */
export function limitConsentPost(request: Request, env: Env): Promise<void> {
  const ip = clientIp(request);
  return enforce(env.REGISTER_LIMITER, ip && `oauth-consent:${ip}`, 'too many sign-in attempts from this IP address');
}
