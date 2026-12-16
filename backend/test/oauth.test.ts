// OAuth 2.1 for MCP (docs/spec/MVP.md D1, issue #33): discovery, dynamic client
// registration, PKCE, the consent page that links an existing AI connection,
// tokens, and the deprecated /mcp/<token> URLs behind MCP_LEGACY_TOKEN_URLS.

import { UnauthorizedError, type OAuthClientProvider } from '@modelcontextprotocol/sdk/client/auth.js';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StreamableHTTPClientTransport } from '@modelcontextprotocol/sdk/client/streamableHttp.js';
import type {
  OAuthClientInformationMixed,
  OAuthClientMetadata,
  OAuthTokens,
} from '@modelcontextprotocol/sdk/shared/auth.js';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import { createExecutionContext } from 'cloudflare:test';
import { env } from 'cloudflare:workers';
import { afterEach, describe, expect, it, vi } from 'vitest';
import worker from '../src/index';
import type { Limiter } from '../src/ratelimit';
import { BASE, api, createToken, pushPlan, register, testBindings, toolJson, toolText } from './helpers';

const REDIRECT_URI = 'https://client.example/callback';

/** Every URL the worker was asked for in a test; checked for leaked secrets. */
let requestedUrls: string[] = [];
/** Env overrides for every request in the current test. */
let testEnv: Partial<Cloudflare.Env> = {};

afterEach(() => {
  requestedUrls = [];
  testEnv = {};
  vi.restoreAllMocks();
});

function send(request: Request, envOverride: Partial<Cloudflare.Env> = {}): Promise<Response> {
  requestedUrls.push(request.url);
  return worker.fetch(request, { ...testBindings(), ...testEnv, ...envOverride } as typeof env, createExecutionContext());
}

const workerFetch = (input: string | URL | Request, init?: RequestInit) => send(new Request(input, init));

async function connection(scopes: string[] = ['read', 'write'], clientName = 'Claude') {
  const { userId, deviceSecret } = await register();
  await pushPlan(deviceSecret);
  const created = await createToken(deviceSecret, scopes, clientName);
  return { userId, deviceSecret, ...created };
}

// ---- a minimal OAuth client and browser, without the SDK ----

function base64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function pkce(): Promise<{ verifier: string; challenge: string }> {
  const verifier = base64url(crypto.getRandomValues(new Uint8Array(32)));
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier));
  return { verifier, challenge: base64url(new Uint8Array(digest)) };
}

async function registerClient(metadata: Record<string, unknown> = {}): Promise<string> {
  const res = await workerFetch(`${BASE}/oauth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      client_name: 'Test AI',
      redirect_uris: [REDIRECT_URI],
      token_endpoint_auth_method: 'none',
      grant_types: ['authorization_code', 'refresh_token'],
      response_types: ['code'],
      ...metadata,
    }),
  });
  expect(res.status).toBe(201);
  return ((await res.json()) as { client_id: string }).client_id;
}

function authorizeUrl(params: Record<string, string>): string {
  const url = new URL(`${BASE}/oauth/authorize`);
  for (const [k, v] of Object.entries({ response_type: 'code', redirect_uri: REDIRECT_URI, state: 'st-1', ...params })) {
    url.searchParams.set(k, v);
  }
  return url.toString();
}

interface ConsentPage {
  response: Response;
  html: string;
  handle: string;
  cookie: string;
}

async function openConsent(url: string): Promise<ConsentPage> {
  const response = await workerFetch(url);
  const html = await response.text();
  expect(response.status, html).toBe(200);
  const handle = /name="handle" value="([^"]+)"/.exec(html)?.[1] ?? '';
  const cookie = (response.headers.get('Set-Cookie') ?? '').split(';')[0];
  expect(handle).not.toBe('');
  expect(cookie).toMatch(/^__Host-oauth-consent/);
  return { response, html, handle, cookie };
}

function submitConsent(
  url: string,
  page: Pick<ConsentPage, 'handle' | 'cookie'>,
  fields: Record<string, string>,
  headers: Record<string, string> = {},
): Promise<Response> {
  return workerFetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded',
      Cookie: page.cookie,
      Origin: BASE,
      'Sec-Fetch-Site': 'same-origin',
      ...headers,
    },
    body: new URLSearchParams({ handle: page.handle, ...fields }).toString(),
  });
}

/** The browser part of the flow: open the consent page, paste, Allow. Returns the redirect. */
async function consent(url: string, pasted: string): Promise<URL> {
  const page = await openConsent(url);
  const res = await submitConsent(url, page, { decision: 'approve', connection: pasted });
  expect(res.status, await res.clone().text()).toBe(302);
  return new URL(res.headers.get('Location')!);
}

async function tokenRequest(fields: Record<string, string>): Promise<Response> {
  return workerFetch(`${BASE}/oauth/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(fields).toString(),
  });
}

async function oauthLogin(pasted: string, scope?: string) {
  const clientId = await registerClient();
  const { verifier, challenge } = await pkce();
  const url = authorizeUrl({
    client_id: clientId,
    code_challenge: challenge,
    code_challenge_method: 'S256',
    resource: `${BASE}/mcp`,
    ...(scope ? { scope } : {}),
  });
  const redirect = await consent(url, pasted);
  const res = await tokenRequest({
    grant_type: 'authorization_code',
    code: redirect.searchParams.get('code')!,
    redirect_uri: REDIRECT_URI,
    client_id: clientId,
    code_verifier: verifier,
    resource: `${BASE}/mcp`,
  });
  expect(res.status).toBe(200);
  const tokens = (await res.json()) as { access_token: string; refresh_token: string; scope: string };
  return { clientId, ...tokens };
}

let rpcId = 0;

function mcpPost(accessToken: string | null, method: string, params: Record<string, unknown> = {}) {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    Accept: 'application/json, text/event-stream',
  };
  if (accessToken) headers.Authorization = `Bearer ${accessToken}`;
  return workerFetch(`${BASE}/mcp`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ jsonrpc: '2.0', id: ++rpcId, method, params }),
  });
}

async function oauthTool(accessToken: string, name: string, args: Record<string, unknown> = {}): Promise<CallToolResult> {
  const res = await mcpPost(accessToken, 'tools/call', { name, arguments: args });
  expect(res.status).toBe(200);
  return ((await res.json()) as { result: CallToolResult }).result;
}

/** Makes every stored access token look expired, as the clock would after its TTL. */
async function expireAccessTokens(userId: string): Promise<void> {
  const { keys } = await env.OAUTH_KV.list({ prefix: `token:${userId}:` });
  expect(keys.length).toBeGreaterThan(0);
  for (const { name } of keys) {
    const record = (await env.OAUTH_KV.get(name, 'json')) as { expiresAt: number };
    await env.OAUTH_KV.put(name, JSON.stringify({ ...record, expiresAt: Math.floor(Date.now() / 1000) - 60 }));
  }
}

const UPDATE_SQUAT = { workoutKey: 'A', exerciseId: 'a-sq', changes: { reps: 3 }, rationale: 'Lower squat reps' };

// ---- SDK client, end to end ----

class TestOAuthClient implements OAuthClientProvider {
  info?: OAuthClientInformationMixed;
  saved?: OAuthTokens;
  verifier = '';
  authorizationUrl?: URL;

  get redirectUrl() {
    return REDIRECT_URI;
  }

  get clientMetadata(): OAuthClientMetadata {
    return {
      client_name: 'SDK test client',
      redirect_uris: [REDIRECT_URI],
      grant_types: ['authorization_code', 'refresh_token'],
      response_types: ['code'],
      token_endpoint_auth_method: 'none',
    };
  }

  clientInformation() {
    return this.info;
  }
  saveClientInformation(info: OAuthClientInformationMixed) {
    this.info = info;
  }
  tokens() {
    return this.saved;
  }
  saveTokens(tokens: OAuthTokens) {
    this.saved = tokens;
  }
  redirectToAuthorization(url: URL) {
    this.authorizationUrl = url;
  }
  saveCodeVerifier(verifier: string) {
    this.verifier = verifier;
  }
  codeVerifier() {
    return this.verifier;
  }
}

describe('OAuth with the MCP SDK client', () => {
  it('discovery → dynamic registration → PKCE authorize → token → tools/list, with no secret in any URL', async () => {
    const { deviceSecret, token, mcpUrl, connectorUrl } = await connection(['read', 'write'], 'Claude');
    expect(connectorUrl).toBe(`${BASE}/mcp`);

    const oauthClient = new TestOAuthClient();
    const transport = new StreamableHTTPClientTransport(new URL(connectorUrl), {
      authProvider: oauthClient,
      fetch: workerFetch,
    });
    // Unauthenticated: 401 → protected resource metadata → AS metadata → register → redirect.
    await expect(new Client({ name: 'sdk', version: '1.0.0' }).connect(transport)).rejects.toBeInstanceOf(
      UnauthorizedError,
    );
    expect(requestedUrls).toEqual(
      expect.arrayContaining([
        `${BASE}/.well-known/oauth-protected-resource/mcp`,
        `${BASE}/.well-known/oauth-authorization-server`,
        `${BASE}/oauth/register`,
      ]),
    );
    expect(oauthClient.info?.client_id).toBeTruthy();
    const authUrl = oauthClient.authorizationUrl!;
    expect(authUrl.origin + authUrl.pathname).toBe(`${BASE}/oauth/authorize`);
    expect(authUrl.searchParams.get('code_challenge_method')).toBe('S256');
    expect(authUrl.searchParams.get('code_challenge')).toBeTruthy();
    expect(authUrl.searchParams.get('resource')).toBe(`${BASE}/mcp`);

    // The user pastes the URL the app showed on the consent page (POST body only).
    const page = await openConsent(authUrl.toString());
    expect(page.html).toContain('SDK test client');
    expect(page.html).toContain('<form method="post">');
    const redirect = await (async () => {
      const res = await submitConsent(authUrl.toString(), page, { decision: 'approve', connection: mcpUrl });
      expect(res.status).toBe(302);
      return new URL(res.headers.get('Location')!);
    })();
    expect(redirect.origin + redirect.pathname).toBe(REDIRECT_URI);
    expect(redirect.searchParams.get('state')).toBe(authUrl.searchParams.get('state'));
    expect(redirect.searchParams.get('iss')).toBe(BASE);

    await transport.finishAuth(redirect.searchParams.get('code')!);
    expect(oauthClient.saved?.access_token).toBeTruthy();
    expect(oauthClient.saved?.refresh_token).toBeTruthy();

    const client = new Client({ name: 'sdk', version: '1.0.0' });
    await client.connect(
      new StreamableHTTPClientTransport(new URL(connectorUrl), { authProvider: oauthClient, fetch: workerFetch }),
    );
    try {
      const { tools } = await client.listTools();
      expect(tools.map((t) => t.name)).toContain('get_plan');
      expect(tools).toHaveLength(7);
      const plan = (await client.callTool({ name: 'get_plan', arguments: {} })) as CallToolResult;
      expect(JSON.parse(toolText(plan)).version).toBe(1);
      const edit = (await client.callTool({ name: 'update_exercise', arguments: UPDATE_SQUAT })) as CallToolResult;
      expect(toolJson(edit)).toMatchObject({ version: 2 });
    } finally {
      await client.close();
    }

    // The edit is attributed to the connection the user linked, and it was used.
    const changes = (await (await api('/v1/changes?sinceVersion=1', deviceSecret)).json()) as any;
    expect(changes.changes[0]).toMatchObject({ source: 'ai', clientName: 'Claude' });
    const [listed] = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
    expect(listed.lastUsedAt).not.toBeNull();

    // No secret in any URL the client or the browser requested.
    const secrets = [token, oauthClient.saved!.access_token, oauthClient.saved!.refresh_token!];
    expect(requestedUrls.length).toBeGreaterThan(5);
    for (const url of requestedUrls) {
      for (const secret of secrets) expect(url).not.toContain(secret);
      expect(url).not.toContain('wp_');
    }
  });
});

// ---- discovery & registration ----

describe('OAuth discovery and registration', () => {
  it('challenges unauthenticated /mcp with the protected resource metadata URL', async () => {
    const res = await mcpPost(null, 'ping');
    expect(res.status).toBe(401);
    expect(res.headers.get('WWW-Authenticate')).toContain(
      `resource_metadata="${BASE}/.well-known/oauth-protected-resource/mcp"`,
    );
  });

  it('publishes RFC 9728 and RFC 8414 metadata with S256 PKCE and registration', async () => {
    const resource = (await (await workerFetch(`${BASE}/.well-known/oauth-protected-resource/mcp`)).json()) as any;
    expect(resource).toMatchObject({ resource: `${BASE}/mcp`, authorization_servers: [BASE] });

    const server = (await (await workerFetch(`${BASE}/.well-known/oauth-authorization-server`)).json()) as any;
    expect(server).toMatchObject({
      issuer: BASE,
      authorization_endpoint: `${BASE}/oauth/authorize`,
      token_endpoint: `${BASE}/oauth/token`,
      registration_endpoint: `${BASE}/oauth/register`,
      code_challenge_methods_supported: ['S256'],
      scopes_supported: ['read', 'write'],
    });
    expect(server.grant_types_supported).toEqual(expect.arrayContaining(['authorization_code', 'refresh_token']));
  });

  it('fails closed without the OAuth KV binding, leaving token URLs working', async () => {
    const { token } = await connection();
    const res = await send(new Request(`${BASE}/.well-known/oauth-authorization-server`), { OAUTH_KV: undefined });
    expect(res.status).toBe(500);
    const legacy = await send(
      new Request(`${BASE}/mcp/${token}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' }),
      }),
      { OAUTH_KV: undefined },
    );
    expect(legacy.status).toBe(200);
  });
});

// ---- consent page ----

describe('OAuth consent page', () => {
  async function pendingRequest(extra: Record<string, string> = {}, metadata: Record<string, unknown> = {}) {
    const clientId = await registerClient(metadata);
    const { challenge } = await pkce();
    return authorizeUrl({ client_id: clientId, code_challenge: challenge, code_challenge_method: 'S256', ...extra });
  }

  it('cannot be framed or cached, takes the secret by POST only and escapes client metadata', async () => {
    const url = await pendingRequest({}, { client_name: '<script>alert(1)</script>' });
    const page = await openConsent(url);
    expect(page.response.headers.get('X-Frame-Options')).toBe('DENY');
    expect(page.response.headers.get('Content-Security-Policy')).toContain("frame-ancestors 'none'");
    expect(page.response.headers.get('Content-Security-Policy')).toContain("default-src 'none'");
    expect(page.response.headers.get('Cache-Control')).toContain('no-store');
    expect(page.response.headers.get('Access-Control-Allow-Origin')).toBeNull();
    expect(page.html).toContain('<form method="post">');
    expect(page.html).toContain('type="password" id="connection" name="connection"');
    expect(page.html).not.toContain('<script>');
    expect(page.html).toContain('&#60;script&#62;');
    expect(page.html).toContain('client.example'); // where access goes
  });

  for (const auth of ['none', 'client_secret_basic']) {
    it(`requires S256 PKCE from every client (${auth}): otherwise invalid_request goes back to it`, async () => {
      const clientId = await registerClient({ token_endpoint_auth_method: auth });
      const { challenge } = await pkce();
      const variants: Array<Record<string, string>> = [{}, { code_challenge: challenge, code_challenge_method: 'plain' }];
      for (const params of variants) {
        const res = await workerFetch(authorizeUrl({ client_id: clientId, ...params }));
        expect(res.status).toBe(302);
        const location = new URL(res.headers.get('Location')!);
        expect(location.origin + location.pathname).toBe(REDIRECT_URI);
        expect(location.searchParams.get('error')).toBe('invalid_request');
        expect(location.searchParams.get('code')).toBeNull();
      }
    });
  }

  it('never redirects to an unknown client or an unregistered redirect URI', async () => {
    const { challenge } = await pkce();
    const unknown = await workerFetch(authorizeUrl({ client_id: 'nope', code_challenge: challenge, code_challenge_method: 'S256' }));
    expect(unknown.status).toBe(400);
    expect(unknown.headers.get('Location')).toBeNull();

    const clientId = await registerClient();
    const url = new URL(authorizeUrl({ client_id: clientId, code_challenge: challenge, code_challenge_method: 'S256' }));
    url.searchParams.set('redirect_uri', 'https://evil.example/callback');
    const wrongRedirect = await workerFetch(url.toString());
    expect(wrongRedirect.status).toBe(400);
    expect(wrongRedirect.headers.get('Location')).toBeNull();
  });

  it('rejects anything but a live connection of this server, and lets the user retry', async () => {
    const { deviceSecret, token, tokenId } = await (async () => {
      const c = await connection();
      return { ...c, tokenId: c.id };
    })();
    const revoked = await createToken(deviceSecret, ['read'], 'Old');
    await api(`/v1/tokens/${revoked.id}`, deviceSecret, 'DELETE');

    const url = await pendingRequest();
    const page = await openConsent(url);
    const attempts: Array<[string, string]> = [
      ['', 'Paste the connection URL'],
      [deviceSecret, 'Paste the connection URL'],
      ['wp_doesnotexist', 'not found'],
      [`${BASE}/mcp/wp_doesnotexist`, 'not found'],
      [revoked.token, 'revoked'],
    ];
    for (const [pasted, message] of attempts) {
      const res = await submitConsent(url, page, { decision: 'approve', connection: pasted });
      expect(res.status).toBe(400);
      expect(res.headers.get('Location')).toBeNull();
      const html = await res.text();
      expect(html).toContain(message);
      expect(html).not.toContain(pasted || '\u0000'); // the secret is not echoed back
    }
    // Same handle and cookie still work with the right connection; the bare token is accepted too.
    const ok = await submitConsent(url, page, { decision: 'approve', connection: ` ${token} ` });
    expect(ok.status).toBe(302);
    expect(new URL(ok.headers.get('Location')!).searchParams.get('code')).toBeTruthy();
    // The handle is single use.
    const again = await submitConsent(url, page, { decision: 'approve', connection: token });
    expect(again.status).toBe(400);
    expect(tokenId).toBeTruthy();
  });

  it('Deny sends access_denied back to the client with its state', async () => {
    const url = await pendingRequest();
    const page = await openConsent(url);
    const res = await submitConsent(url, page, { decision: 'deny' });
    expect(res.status).toBe(302);
    const location = new URL(res.headers.get('Location')!);
    expect(location.searchParams.get('error')).toBe('access_denied');
    expect(location.searchParams.get('state')).toBe('st-1');
    expect(location.searchParams.get('code')).toBeNull();
  });

  it('refuses cross-site posts and posts from another browser (no consent cookie)', async () => {
    const { mcpUrl } = await connection();
    const url = await pendingRequest();
    const page = await openConsent(url);
    const crossSite = await submitConsent(url, page, { decision: 'approve', connection: mcpUrl }, {
      Origin: 'https://evil.example',
      'Sec-Fetch-Site': 'cross-site',
    });
    expect(crossSite.status).toBe(403);
    const otherBrowser = await submitConsent(url, { handle: page.handle, cookie: '' }, { decision: 'approve', connection: mcpUrl });
    expect(otherBrowser.status).toBe(400);
    expect(otherBrowser.headers.get('Location')).toBeNull();
  });
});

// ---- tokens: scopes, expiry, refresh, revocation ----

describe('OAuth tokens', () => {
  it('rejects unknown and expired access tokens with a 401 challenge; refresh issues a working one', async () => {
    const { userId, mcpUrl } = await connection();
    const { access_token, refresh_token, clientId } = await oauthLogin(mcpUrl);
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);

    for (const bad of ['not-a-token', `${userId}:grant:secret`, `${access_token}x`]) {
      const res = await mcpPost(bad, 'ping');
      expect(res.status).toBe(401);
      expect(res.headers.get('WWW-Authenticate')).toContain('error="invalid_token"');
    }

    await expireAccessTokens(userId);
    const expired = await mcpPost(access_token, 'ping');
    expect(expired.status).toBe(401);
    expect(expired.headers.get('WWW-Authenticate')).toContain('error="invalid_token"');

    const refreshed = await tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId });
    expect(refreshed.status).toBe(200);
    const next = (await refreshed.json()) as { access_token: string };
    expect(next.access_token).not.toBe(access_token);
    expect((await mcpPost(next.access_token, 'ping')).status).toBe(200);
  });

  it('a revoked connection ends OAuth access at once and refresh is refused', async () => {
    const { userId, id: tokenId, mcpUrl } = await connection();
    const { access_token, refresh_token, clientId } = await oauthLogin(mcpUrl);
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);

    // Revoke in D1 only, to prove the per-request check alone ends access.
    await env.DB.prepare('UPDATE api_tokens SET revoked_at = ? WHERE id = ?').bind(new Date().toISOString(), tokenId).run();
    const res = await mcpPost(access_token, 'ping');
    expect(res.status).toBe(401);
    expect(res.headers.get('WWW-Authenticate')).toContain('error="invalid_token"');
    expect(res.headers.get('WWW-Authenticate')).toContain('resource_metadata=');

    const refreshed = await tokenRequest({ grant_type: 'refresh_token', refresh_token, client_id: clientId });
    expect(refreshed.status).toBe(400);
    expect(((await refreshed.json()) as any).error).toBe('invalid_grant');
    expect(userId).toBeTruthy();
  });

  it('revoking in the app or deleting the account also removes the grants from KV', async () => {
    const { userId, deviceSecret, id: tokenId, mcpUrl } = await connection();
    const other = await createToken(deviceSecret, ['read'], 'ChatGPT');
    await oauthLogin(mcpUrl);
    const kept = await oauthLogin(other.mcpUrl);
    const grants = async () => (await env.OAUTH_KV.list({ prefix: `grant:${userId}:` })).keys.length;
    expect(await grants()).toBe(2);

    expect((await api(`/v1/tokens/${tokenId}`, deviceSecret, 'DELETE')).status).toBe(204);
    expect(await grants()).toBe(1);
    expect((await mcpPost(kept.access_token, 'ping')).status).toBe(200);

    expect((await api('/v1/account', deviceSecret, 'DELETE')).status).toBe(204);
    expect(await grants()).toBe(0);
    expect((await mcpPost(kept.access_token, 'ping')).status).toBe(401);
  });

  it("is limited by the connection's read/write setting in the app, live", async () => {
    const { deviceSecret, id: tokenId, mcpUrl } = await connection(['read', 'write']);
    const { access_token } = await oauthLogin(mcpUrl);
    expect((await oauthTool(access_token, 'update_exercise', UPDATE_SQUAT)).isError).toBeFalsy();

    await api(`/v1/tokens/${tokenId}`, deviceSecret, 'PATCH', { scopes: ['read'] });
    const blocked = await oauthTool(access_token, 'update_exercise', UPDATE_SQUAT);
    expect(blocked.isError).toBe(true);
    expect(toolText(blocked)).toContain('read-only');
    expect((await oauthTool(access_token, 'get_plan')).isError).toBeFalsy();

    await api(`/v1/tokens/${tokenId}`, deviceSecret, 'PATCH', { scopes: ['read', 'write'] });
    const again = await oauthTool(access_token, 'update_exercise', { ...UPDATE_SQUAT, changes: { reps: 2 } });
    expect(toolJson(again)).toMatchObject({ version: 3 });
  });

  it('a client that asked only for read cannot write, even on a read-write connection', async () => {
    const { mcpUrl } = await connection(['read', 'write']);
    const { access_token, scope } = await oauthLogin(mcpUrl, 'read');
    expect(scope).toBe('read');
    expect((await oauthTool(access_token, 'get_plan')).isError).toBeFalsy();
    expect((await oauthTool(access_token, 'update_exercise', UPDATE_SQUAT)).isError).toBe(true);
  });

  it('counts OAuth calls against the per-connection rate limit, keyed by connection id', async () => {
    const { id: tokenId, mcpUrl } = await connection();
    const { access_token } = await oauthLogin(mcpUrl);
    const keys: string[] = [];
    let calls = 0;
    const limiter: Limiter = {
      async limit({ key }) {
        keys.push(key);
        return { success: ++calls <= 1 };
      },
    };
    testEnv = { MCP_TOKEN_LIMITER: limiter } as Partial<Cloudflare.Env>;
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);
    const limited = await mcpPost(access_token, 'ping');
    expect(limited.status).toBe(429);
    expect(limited.headers.get('Retry-After')).toBe('60');
    expect(keys).toEqual([`mcp-token:${tokenId}`, `mcp-token:${tokenId}`]);
  });

  it('does not accept an OAuth access token on /v1 or a device secret on /mcp', async () => {
    const { deviceSecret, mcpUrl } = await connection();
    const { access_token } = await oauthLogin(mcpUrl);
    expect((await api('/v1/plan', access_token)).status).toBe(401);
    expect((await mcpPost(deviceSecret, 'ping')).status).toBe(401);
  });
});

// ---- deprecated token URLs ----

describe('deprecated /mcp/<token> URLs (MCP_LEGACY_TOKEN_URLS)', () => {
  const ping = (url: string, envOverride: Partial<Cloudflare.Env> = {}, headers: Record<string, string> = {}) =>
    send(
      new Request(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream', ...headers },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' }),
      }),
      envOverride,
    );

  function captureLogs() {
    const lines: string[] = [];
    for (const level of ['log', 'info', 'warn', 'error', 'debug'] as const) {
      vi.spyOn(console, level).mockImplementation((...args: unknown[]) => {
        lines.push(args.map(String).join(' '));
      });
    }
    return lines;
  }

  it('work by default and log a deprecation notice that names the connection, never the token', async () => {
    const { token, id, mcpUrl } = await connection();
    expect(mcpUrl).toBe(`${BASE}/mcp/${token}`);
    const logs = captureLogs();
    expect((await ping(mcpUrl)).status).toBe(200);
    expect(logs.some((l) => l.includes('Deprecated MCP token URL') && l.includes(id))).toBe(true);
    for (const line of logs) expect(line).not.toContain(token);
  });

  it('do not log the token when it is unknown or revoked either', async () => {
    const { token, id, deviceSecret } = await connection();
    await api(`/v1/tokens/${id}`, deviceSecret, 'DELETE');
    const logs = captureLogs();
    expect((await ping(`${BASE}/mcp/${token}`)).status).toBe(403);
    expect((await ping(`${BASE}/mcp/wp_unknown_secret`)).status).toBe(401);
    for (const line of logs) {
      expect(line).not.toContain(token);
      expect(line).not.toContain('wp_unknown_secret');
    }
  });

  for (const off of ['false', '0', 'off']) {
    it(`return 410 without authenticating when the flag is "${off}"`, async () => {
      const { token, deviceSecret } = await connection();
      const logs = captureLogs();
      const res = await ping(`${BASE}/mcp/${token}`, { MCP_LEGACY_TOKEN_URLS: off });
      expect(res.status).toBe(410);
      const body = (await res.json()) as { error: string };
      expect(body.error).toContain(`${BASE}/mcp`);
      expect(body.error).not.toContain(token);
      for (const line of logs) expect(line).not.toContain(token);
      const [listed] = (await (await api('/v1/tokens', deviceSecret)).json()) as any[];
      expect(listed.lastUsedAt).toBeNull();

      // A token in the Authorization header is not in a URL, so it keeps working.
      expect((await ping(`${BASE}/mcp`, { MCP_LEGACY_TOKEN_URLS: off }, { Authorization: `Bearer ${token}` })).status).toBe(200);
    });
  }

  it('are no longer handed out once the flag is off', async () => {
    const { deviceSecret } = await register();
    const res = await send(
      new Request(`${BASE}/v1/tokens`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${deviceSecret}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ clientName: 'Claude', scopes: ['read'] }),
      }),
      { MCP_LEGACY_TOKEN_URLS: 'false' },
    );
    expect(res.status).toBe(201);
    const body = (await res.json()) as { token: string; mcpUrl: string; connectorUrl: string };
    expect(body.mcpUrl).toBe(`${BASE}/mcp`);
    expect(body.connectorUrl).toBe(`${BASE}/mcp`);
    expect(body.mcpUrl).not.toContain(body.token);
  });

  it('can still be pasted on the consent page once the flag is off, to link an existing connection', async () => {
    const { mcpUrl } = await connection(); // handed out while the flag was on
    expect(mcpUrl).toContain('/mcp/wp_');
    testEnv = { MCP_LEGACY_TOKEN_URLS: 'false' };
    const { access_token } = await oauthLogin(mcpUrl);
    expect((await mcpPost(access_token, 'ping')).status).toBe(200);
  });
});
