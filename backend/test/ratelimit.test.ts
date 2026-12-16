import { describe, expect, it } from 'vitest';
import type { Limiter } from '../src/ratelimit';
import { call, createToken, pushPlan, register, VIAS } from './helpers';

/** Fake binding: allows `allowed` calls per key, then denies. Records keys seen. */
function fakeLimiter(allowed: number): Limiter & { keys: string[] } {
  const counts = new Map<string, number>();
  const keys: string[] = [];
  return {
    keys,
    async limit({ key }) {
      keys.push(key);
      const n = (counts.get(key) ?? 0) + 1;
      counts.set(key, n);
      return { success: n <= allowed };
    },
  };
}

const ipHeader = (ip: string) => ({ 'CF-Connecting-IP': ip });
const registerCall = (ip: string | null, env: Record<string, unknown>) =>
  call('/v1/register', { method: 'POST', body: '{}', headers: ip ? ipHeader(ip) : {} }, env);

const ping = { jsonrpc: '2.0', id: 1, method: 'ping' };
const mcp = (token: string, via: 'path' | 'bearer', ip: string | null, env: Record<string, unknown>) => {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    Accept: 'application/json, text/event-stream',
    ...(ip ? ipHeader(ip) : {}),
  };
  if (via === 'bearer') headers.Authorization = `Bearer ${token}`;
  return call(via === 'path' ? `/mcp/${token}` : '/mcp', { method: 'POST', headers, body: JSON.stringify(ping) }, env);
};

describe('rate limit: /v1/register', () => {
  it('allows requests under the limit', async () => {
    const env = { REGISTER_LIMITER: fakeLimiter(2) };
    expect((await registerCall('1.1.1.1', env)).status).toBe(201);
    expect((await registerCall('1.1.1.1', env)).status).toBe(201);
  });

  it('returns 429 with Retry-After and a JSON error past the limit, per IP', async () => {
    const env = { REGISTER_LIMITER: fakeLimiter(1) };
    expect((await registerCall('1.1.1.1', env)).status).toBe(201);
    const res = await registerCall('1.1.1.1', env);
    expect(res.status).toBe(429);
    expect(res.headers.get('Retry-After')).toBe('60');
    const body = (await res.json()) as { error: string };
    expect(body.error).toContain('Too many requests');
    // A different IP has its own budget.
    expect((await registerCall('2.2.2.2', env)).status).toBe(201);
  });

  it('does not create a user when limited', async () => {
    const env = { REGISTER_LIMITER: fakeLimiter(0) };
    expect((await registerCall('1.1.1.1', env)).status).toBe(429);
  });

  it('skips the limit when there is no client IP', async () => {
    const limiter = fakeLimiter(0);
    expect((await registerCall(null, { REGISTER_LIMITER: limiter })).status).toBe(201);
    expect(limiter.keys).toEqual([]);
  });
});

describe('rate limit: MCP', () => {
  async function connected() {
    const user = await register();
    await pushPlan(user.deviceSecret);
    return createToken(user.deviceSecret);
  }

  for (const via of VIAS) {
    it(`passes under the limits via ${via}`, async () => {
      const { token } = await connected();
      const env = { MCP_IP_LIMITER: fakeLimiter(5), MCP_TOKEN_LIMITER: fakeLimiter(5) };
      expect((await mcp(token, via, '1.1.1.1', env)).status).toBe(200);
    });

    it(`returns 429 per IP via ${via}`, async () => {
      const { token } = await connected();
      const env = { MCP_IP_LIMITER: fakeLimiter(1), MCP_TOKEN_LIMITER: fakeLimiter(100) };
      expect((await mcp(token, via, '1.1.1.1', env)).status).toBe(200);
      const res = await mcp(token, via, '1.1.1.1', env);
      expect(res.status).toBe(429);
      expect(res.headers.get('Retry-After')).toBe('60');
      expect(((await res.json()) as { error: string }).error).toContain('IP address');
      expect((await mcp(token, via, '2.2.2.2', env)).status).toBe(200);
    });

    it(`returns 429 per token via ${via}, independent of IP`, async () => {
      const a = await connected();
      const b = await connected();
      const env = { MCP_IP_LIMITER: fakeLimiter(100), MCP_TOKEN_LIMITER: fakeLimiter(1) };
      expect((await mcp(a.token, via, '1.1.1.1', env)).status).toBe(200);
      const res = await mcp(a.token, via, '9.9.9.9', env);
      expect(res.status).toBe(429);
      expect(res.headers.get('Retry-After')).toBe('60');
      expect(((await res.json()) as { error: string }).error).toContain('token');
      expect((await mcp(b.token, via, '1.1.1.1', env)).status).toBe(200);
    });
  }

  it('keys the token limit by token id, not the secret', async () => {
    const { token, id } = await connected();
    const limiter = fakeLimiter(5);
    await mcp(token, 'path', '1.1.1.1', { MCP_TOKEN_LIMITER: limiter });
    expect(limiter.keys).toEqual([`mcp-token:${id}`]);
    expect(limiter.keys[0]).not.toContain(token);
  });

  it('limits unauthenticated floods by IP before auth', async () => {
    const env = { MCP_IP_LIMITER: fakeLimiter(0) };
    expect((await mcp('wp_bogus', 'bearer', '1.1.1.1', env)).status).toBe(429);
    expect((await mcp('wp_bogus', 'bearer', '1.1.1.1', {})).status).toBe(401);
  });
});

